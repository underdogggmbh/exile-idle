//go:build windows

// poe-hotkey is the small helper that runs next to the game.
//
// While Path of Exile is the active window it listens for one hotkey (Ctrl+B by default).
// On a press it sends PoE's own copy command (Ctrl+C) for the hovered item, reads the item text
// from the clipboard, puts the old clipboard text back, and sends the item to the game over
// localhost UDP. One key press does exactly one copy, the same thing PoE trade tools do.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

const version = "0.1.0"

var (
	user32   = windows.NewLazySystemDLL("user32.dll")
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")

	procRegisterHotKey             = user32.NewProc("RegisterHotKey")
	procUnregisterHotKey           = user32.NewProc("UnregisterHotKey")
	procGetMessageW                = user32.NewProc("GetMessageW")
	procSetTimer                   = user32.NewProc("SetTimer")
	procGetForegroundWindow        = user32.NewProc("GetForegroundWindow")
	procGetWindowThreadProcessId   = user32.NewProc("GetWindowThreadProcessId")
	procSendInput                  = user32.NewProc("SendInput")
	procGetAsyncKeyState           = user32.NewProc("GetAsyncKeyState")
	procMapVirtualKeyW             = user32.NewProc("MapVirtualKeyW")
	procOpenClipboard              = user32.NewProc("OpenClipboard")
	procCloseClipboard             = user32.NewProc("CloseClipboard")
	procEmptyClipboard             = user32.NewProc("EmptyClipboard")
	procGetClipboardData           = user32.NewProc("GetClipboardData")
	procSetClipboardData           = user32.NewProc("SetClipboardData")
	procIsClipboardFormatAvailable = user32.NewProc("IsClipboardFormatAvailable")
	procGetClipboardSequenceNumber = user32.NewProc("GetClipboardSequenceNumber")
	procGlobalAlloc                = kernel32.NewProc("GlobalAlloc")
	procGlobalFree                 = kernel32.NewProc("GlobalFree")
	procGlobalLock                 = kernel32.NewProc("GlobalLock")
	procGlobalUnlock               = kernel32.NewProc("GlobalUnlock")
)

const (
	wmHotkey = 0x0312
	wmTimer  = 0x0113

	modAlt      = 0x0001
	modControl  = 0x0002
	modShift    = 0x0004
	modNoRepeat = 0x4000

	vkControl = 0x11
	vkMenu    = 0x12
	vkShift   = 0x10
	vkC       = 0x43

	inputKeyboard  = 1
	keyeventfKeyUp = 0x0002

	cfUnicodeText = 13
	gmemMoveable  = 0x0002

	hotkeyID = 1
)

type winMsg struct {
	Hwnd     uintptr
	Message  uint32
	WParam   uintptr
	LParam   uintptr
	Time     uint32
	PtX      int32
	PtY      int32
	LPrivate uint32
}

// keyboardInput matches the Win32 INPUT struct (40 bytes on 64 bit) with the keyboard member set.
type keyboardInput struct {
	Type      uint32
	_         uint32
	Vk        uint16
	Scan      uint16
	Flags     uint32
	Time      uint32
	ExtraInfo uintptr
	_         [8]byte
}

type helper struct {
	conn       *net.UDPConn
	mods       uint32
	key        uint32
	hotkeyName string
	advanced   bool
	anyWindow  bool
	parent     windows.Handle
	registered bool
	poeFocused bool
	lastStatus time.Time
}

func main() {
	port := flag.Int("port", 47811, "UDP port the game listens on")
	keyName := flag.String("key", "B", "hotkey key: a letter, a digit or F1 to F12")
	modNames := flag.String("mods", "ctrl", "hotkey modifiers, comma separated: ctrl, alt, shift")
	parentPID := flag.Int("parent", 0, "exit when this process (the game) exits")
	advanced := flag.Bool("advanced", false, "copy with Ctrl+Alt+C to get mod tiers (can leave PoE tooltips stuck)")
	anyWindow := flag.Bool("any-window", false, "react in every window, not just Path of Exile (for testing)")
	logPath := flag.String("log", "", "write a log file here")
	flag.Parse()

	if *logPath != "" {
		if f, err := os.Create(*logPath); err == nil {
			log.SetOutput(io.MultiWriter(os.Stderr, f))
		}
	}

	// Only one helper at a time, so an old one left behind cannot steal the hotkey.
	mutexName, _ := windows.UTF16PtrFromString("Local\\ExileIdlePoeHotkey")
	if _, err := windows.CreateMutex(nil, false, mutexName); err == windows.ERROR_ALREADY_EXISTS {
		log.Println("another poe-hotkey is already running, exiting")
		return
	}

	key, err := parseKey(*keyName)
	if err != nil {
		log.Fatal(err)
	}
	mods, err := parseMods(*modNames)
	if err != nil {
		log.Fatal(err)
	}

	conn, err := net.DialUDP("udp", nil, &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: *port})
	if err != nil {
		log.Fatal(err)
	}

	h := &helper{
		conn:       conn,
		mods:       mods,
		key:        key,
		hotkeyName: hotkeyLabel(*modNames, *keyName),
		advanced:   *advanced,
		anyWindow:  *anyWindow,
	}
	if *parentPID > 0 {
		h.parent, err = windows.OpenProcess(windows.SYNCHRONIZE, false, uint32(*parentPID))
		if err != nil {
			log.Fatalf("cannot watch the game process: %v", err)
		}
	}

	log.Printf("poe-hotkey %s: %s, sending to 127.0.0.1:%d", version, h.hotkeyName, *port)
	h.send(map[string]any{"type": "hello", "version": version, "hotkey": h.hotkeyName})
	h.run()
}

// run is the Win32 message loop. Hotkeys and timers arrive as thread messages.
func (h *helper) run() {
	runtime.LockOSThread()
	procSetTimer.Call(0, 0, 250, 0)
	var m winMsg
	for {
		r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			return
		}
		switch m.Message {
		case wmTimer:
			if !h.tick() {
				return
			}
		case wmHotkey:
			if m.WParam == hotkeyID {
				h.capture()
			}
		}
	}
}

// tick keeps the hotkey registered only while PoE is in front, so Ctrl+B keeps working in other apps.
// Returns false when the game has exited.
func (h *helper) tick() bool {
	if h.parent != 0 {
		if ev, _ := windows.WaitForSingleObject(h.parent, 0); ev == windows.WAIT_OBJECT_0 {
			log.Println("game exited, stopping")
			return false
		}
	}
	focused := h.anyWindow || poeInFront()
	if focused && !h.registered {
		r, _, err := procRegisterHotKey.Call(0, hotkeyID, uintptr(h.mods|modNoRepeat), uintptr(h.key))
		if r == 0 {
			log.Printf("could not register %s: %v", h.hotkeyName, err)
			h.send(map[string]any{"type": "error", "message": fmt.Sprintf("%s is taken by another program", h.hotkeyName)})
			h.anyWindow = false
		} else {
			h.registered = true
		}
	} else if !focused && h.registered {
		procUnregisterHotKey.Call(0, hotkeyID)
		h.registered = false
	}
	if focused != h.poeFocused || time.Since(h.lastStatus) > 5*time.Second {
		h.poeFocused = focused
		h.lastStatus = time.Now()
		h.send(map[string]any{"type": "status", "poe_focused": focused, "hotkey": h.hotkeyName})
	}
	return true
}

func (h *helper) capture() {
	if !h.anyWindow && !poeInFront() {
		return
	}
	oldSeq := clipboardSequence()
	oldText, hadText := readClipboard()

	h.pressCopy()

	var text string
	deadline := time.Now().Add(600 * time.Millisecond)
	for time.Now().Before(deadline) {
		time.Sleep(15 * time.Millisecond)
		if clipboardSequence() != oldSeq {
			time.Sleep(15 * time.Millisecond)
			text, _ = readClipboard()
			break
		}
	}

	if text != "" && hadText {
		writeClipboard(oldText)
	}

	if strings.HasPrefix(strings.TrimSpace(text), "Item Class:") {
		log.Printf("item copied (%d chars)", len(text))
		h.send(map[string]any{"type": "item", "text": text})
	} else {
		log.Println("no item under the cursor")
		h.send(map[string]any{"type": "miss"})
	}
}

// pressCopy sends Ctrl+C (or Ctrl+Alt+C in advanced mode). The player is usually still holding
// Ctrl from the hotkey, so most of the time this is just one C tap.
func (h *helper) pressCopy() {
	ctrlHeld := keyDown(vkControl)
	altHeld := keyDown(vkMenu)
	shiftHeld := keyDown(vkShift)

	var inputs []keyboardInput
	if shiftHeld {
		inputs = append(inputs, keyEvent(vkShift, true))
	}
	if !ctrlHeld {
		inputs = append(inputs, keyEvent(vkControl, false))
	}
	if h.advanced && !altHeld {
		inputs = append(inputs, keyEvent(vkMenu, false))
	}
	inputs = append(inputs, keyEvent(vkC, false), keyEvent(vkC, true))
	if h.advanced && !altHeld {
		inputs = append(inputs, keyEvent(vkMenu, true))
	}
	if !ctrlHeld {
		inputs = append(inputs, keyEvent(vkControl, true))
	}
	if shiftHeld {
		inputs = append(inputs, keyEvent(vkShift, false))
	}
	// One event at a time with a short gap, so the game sees every press and release.
	for i := range inputs {
		procSendInput.Call(1, uintptr(unsafe.Pointer(&inputs[i])), unsafe.Sizeof(inputs[i]))
		time.Sleep(8 * time.Millisecond)
	}
}

func (h *helper) send(payload map[string]any) {
	data, err := json.Marshal(payload)
	if err != nil {
		return
	}
	if _, err := h.conn.Write(data); err != nil {
		log.Printf("send failed: %v", err)
	}
}

func keyEvent(vk uint16, up bool) keyboardInput {
	scan, _, _ := procMapVirtualKeyW.Call(uintptr(vk), 0)
	in := keyboardInput{Type: inputKeyboard, Vk: vk, Scan: uint16(scan)}
	if up {
		in.Flags = keyeventfKeyUp
	}
	return in
}

func keyDown(vk uintptr) bool {
	r, _, _ := procGetAsyncKeyState.Call(vk)
	return r&0x8000 != 0
}

// poeInFront reports whether the active window belongs to Path of Exile (1 or 2).
func poeInFront() bool {
	hwnd, _, _ := procGetForegroundWindow.Call()
	if hwnd == 0 {
		return false
	}
	var pid uint32
	procGetWindowThreadProcessId.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	if pid == 0 {
		return false
	}
	proc, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return false
	}
	defer windows.CloseHandle(proc)
	buf := make([]uint16, windows.MAX_PATH)
	size := uint32(len(buf))
	if err := windows.QueryFullProcessImageName(proc, 0, &buf[0], &size); err != nil {
		return false
	}
	exe := strings.ToLower(filepath.Base(windows.UTF16ToString(buf[:size])))
	return strings.HasPrefix(exe, "pathofexile")
}

func clipboardSequence() uint32 {
	r, _, _ := procGetClipboardSequenceNumber.Call()
	return uint32(r)
}

func openClipboard() bool {
	for i := 0; i < 20; i++ {
		if r, _, _ := procOpenClipboard.Call(0); r != 0 {
			return true
		}
		time.Sleep(10 * time.Millisecond)
	}
	return false
}

func readClipboard() (string, bool) {
	if r, _, _ := procIsClipboardFormatAvailable.Call(cfUnicodeText); r == 0 {
		return "", false
	}
	if !openClipboard() {
		return "", false
	}
	defer procCloseClipboard.Call()
	handle, _, _ := procGetClipboardData.Call(cfUnicodeText)
	if handle == 0 {
		return "", false
	}
	ptr, _, _ := procGlobalLock.Call(handle)
	if ptr == 0 {
		return "", false
	}
	defer procGlobalUnlock.Call(handle)
	return windows.UTF16PtrToString((*uint16)(unsafe.Pointer(ptr))), true
}

func writeClipboard(text string) {
	utf16, err := windows.UTF16FromString(text)
	if err != nil {
		return
	}
	handle, _, _ := procGlobalAlloc.Call(gmemMoveable, uintptr(len(utf16)*2))
	if handle == 0 {
		return
	}
	ptr, _, _ := procGlobalLock.Call(handle)
	if ptr == 0 {
		procGlobalFree.Call(handle)
		return
	}
	copy(unsafe.Slice((*uint16)(unsafe.Pointer(ptr)), len(utf16)), utf16)
	procGlobalUnlock.Call(handle)

	if !openClipboard() {
		procGlobalFree.Call(handle)
		return
	}
	defer procCloseClipboard.Call()
	procEmptyClipboard.Call()
	if r, _, _ := procSetClipboardData.Call(cfUnicodeText, handle); r == 0 {
		procGlobalFree.Call(handle)
	}
}

func parseKey(name string) (uint32, error) {
	name = strings.ToUpper(strings.TrimSpace(name))
	if len(name) == 1 && ((name[0] >= 'A' && name[0] <= 'Z') || (name[0] >= '0' && name[0] <= '9')) {
		return uint32(name[0]), nil
	}
	var n int
	if _, err := fmt.Sscanf(name, "F%d", &n); err == nil && n >= 1 && n <= 12 {
		return uint32(0x70 + n - 1), nil
	}
	return 0, fmt.Errorf("unknown key %q", name)
}

func parseMods(names string) (uint32, error) {
	var mods uint32
	for _, part := range strings.Split(strings.ToLower(names), ",") {
		switch strings.TrimSpace(part) {
		case "ctrl", "control":
			mods |= modControl
		case "alt":
			mods |= modAlt
		case "shift":
			mods |= modShift
		case "", "none":
		default:
			return 0, fmt.Errorf("unknown modifier %q", part)
		}
	}
	return mods, nil
}

func hotkeyLabel(mods, key string) string {
	var parts []string
	for _, part := range strings.Split(mods, ",") {
		part = strings.TrimSpace(part)
		if part == "" || part == "none" {
			continue
		}
		parts = append(parts, strings.ToUpper(part[:1])+strings.ToLower(part[1:]))
	}
	return strings.Join(append(parts, strings.ToUpper(key)), "+")
}
