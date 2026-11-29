# Playing together at the LAN

One PC hosts the stronghold, the other joins it. There is one company, one armory and one save (on the host).
Both players send items with Ctrl+B and both can do everything. The joining PC's own stronghold waits,
untouched, and comes back when it leaves.

## Before the LAN (do it on Dec 11)

1. Both PCs run the same build. Either pull `main` on both and run the project, or export one
   `ExileIdle.exe` (in the editor: Project, Export, Windows Desktop, Export Project; the editor offers to
   download the 4.7.1 export templates the first time) and copy that one file to both PCs. The Ctrl+B
   helper is packed inside it. Two different builds refuse each other with a clear message.
2. Start the game on the host PC and click **Play together** on the title screen (or the gamepad in the top
   bar), then **Host this stronghold**.
   Windows asks whether the game may use the network: allow it, and tick **Public networks** too.
   LAN party networks are often marked public, and a blocked game is the most likely reason a join fails.
3. On the other PC open the gamepad and join once, so Windows asks there too, while nobody is in PoE2.
4. On both PCs set PoE2 to **Windowed Fullscreen** (Options, Graphics). Then the overlay shows on top of PoE2:
   switch to PoE2, press Ctrl+B on an item, and its card should appear at the left edge. If it sits in the
   way, the overlay button in the game's top bar has **Move it**. When the game runs from the Godot editor
   and no overlay appears, turn off the editor's Game tab embedding (or use the exported `ExileIdle.exe`).

## At the LAN

- **Both:** type your name on the title screen first: it goes on the items you send and on the news of
  what you do.
- **Host:** **Play together**, then **Host this stronghold**. The box shows the address the friend can use.
  The gamepad in the top bar then shows an hourglass until the friend is in, then their name.
- **Friend:** **Play together** on the title screen. The host's stronghold shows up under "Listening for
  strongholds"; click the green **Join**. If nothing shows up (some networks block the call-out), type the
  host's address and click Join. The first time, the story plays before the stronghold opens.

After that nothing needs doing. If either game restarts (a crash, a new build), its title screen's green
button is **Continue and host** or **Join (host) again**: one click picks the session up. If the host goes
away, the friend's gamepad shows a red "!" and the game keeps trying every few seconds; nothing changes on
that screen meanwhile.

**Stop hosting**, **Leave** or **Play alone** in the box end it, also for the next start.

## What is shared and what is not

- Shared: everything in the stronghold, the company, the armory, the war table, the news.
- Per PC: sound and volume, window place, the guide being hidden, which news you have read, your name, and
  the Ctrl+B helper (each PC runs its own).
- Only the host saves, and the host's game must stay open for time to run.

## Ports

UDP 47812 (the game) and UDP 47813 (finding hosts). The Ctrl+B helper uses 47811 on the PC itself only.
