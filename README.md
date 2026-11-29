# Reel Notes

Save Instagram reels and posts, then brainstorm off them. Each one gets its own dotted moodboard. The reel sits in the middle and your sticky notes connect to it with pencil lines.

<p>
  <img src="docs/folders.jpg" width="19%">
  <img src="docs/list.jpg" width="19%">
  <img src="docs/board.jpg" width="19%">
  <img src="docs/editor.jpg" width="19%">
  <img src="docs/board-dark.jpg" width="19%">
</p>

Built in SwiftUI using Apple's standard components (lists, toolbars, sheets, swipe actions, search), so it looks and behaves like Apple Notes. It picks up the iOS 26 glass look automatically.

---

## Install it on your iPhone for free

You need your Mac, a cable, and a free Apple ID. You don't need the $99 developer membership.

### One-time setup (about 20 minutes, mostly waiting for Xcode to download)

1. **Install Xcode** from the Mac App Store. It's free and large. Open it once and let it install the iOS components when it asks.
2. **Sign in.** In Xcode, go to **Settings → Accounts**, click **+**, choose **Apple ID**, and sign in with your normal Apple ID.
3. **Open the project.** Download it (on GitHub: **Code → Download ZIP**), unzip it, and double-click `ReelNotes.xcodeproj`.
4. **Pick your team (do this for both targets).**
   - Click the blue **ReelNotes** icon at the top of the left sidebar.
   - Under **Targets**, select **ReelNotes** and open the **Signing & Capabilities** tab. Set **Team** to *Your Name (Personal Team)*.
   - Select the **ShareExtension** target and set the same Team.
5. **Plug in your iPhone.** Tap **Trust** on the phone. Then select your iPhone in the device menu at the top of the Xcode window.
6. **Turn on Developer Mode** on the iPhone: **Settings → Privacy & Security → Developer Mode → On**. The phone restarts. This option only appears after you've plugged the phone into Xcode once.
7. **Press ▶ (Run)** or ⌘R. If your Mac asks for your keychain password, enter your Mac login password and click **Always Allow**.
8. **Trust yourself on the phone.** If the iPhone says "Untrusted Developer", go to **Settings → General → VPN & Device Management**, tap your Apple ID, then tap **Trust**.

Reel Notes is now on your home screen.

### Add it to Instagram's share menu (one time)

Open any reel and tap the **share (paper plane)** button. Tap **Share to…** (or **More**) to open the iPhone share sheet. Scroll to the end of the row of apps and tap **More**, then turn on **Reel Notes** and drag it near the top. From then on it's one tap.

### Every 7 days

Free installs expire after 7 days. When that happens, plug the phone in, open the project in Xcode, and press ▶. **Your boards are kept**, as long as you don't delete the app.

Tip: after the first install, go to Xcode → **Window → Devices and Simulators**, select your phone and tick **Connect via network**. Then you can reinstall over Wi-Fi without the cable.

---

## Using it

| Do this | To |
|---|---|
| Share a reel/post from Instagram → **Reel Notes** | Create a board with it in the middle (add a title and a first thought right in the share sheet) |
| **Tap anywhere** on the dotted board | Add a sticky note there, connected to the reel |
| **Drag** a note | Move it (the pencil line follows) |
| **Drag** the background, **pinch** | Pan and zoom around the board |
| **Tap the reel** | Watch it or swipe the carousel in a half-height sheet while you keep working on the board |
| **Long-press a note** | Branch Off (a new note connected to this one), Color, Connect To (re-point the line), Delete |
| **⊕ scope** button | Snap back to the reel |
| Compose button | Paste a link manually, or start a blank board around an idea |
| Swipe a board in the list | Pin (right), Move / Delete (left) |

Deleted boards go to **Recently Deleted** for 30 days, like in Notes.

---

## Troubleshooting

- **"Bundle identifier is not available"**: open `Config/Base.xcconfig` and change `com.rorylennon.reelnotes` to something unique, e.g. `com.yourname.reelnotes`.
- **App Groups shows a red error in Signing & Capabilities**: click the small refresh button next to App Groups, or tick `group.com.rorylennon.reelnotes`. If it still fails, change that ID in both `.entitlements` files and both `Info.plist` files to something unique, e.g. `group.com.yourname.reelnotes`.
- **Reel Notes isn't in the share sheet**: run the app once from Xcode first, then check the share sheet's **More** list.
- **No thumbnail on a board**: long-press the reel and choose **Refresh Preview**. Instagram sometimes blocks previews for a minute.

## Going to TestFlight later

If you ever get the paid Apple Developer membership, nothing in the code needs to change. Choose **Product → Archive** in Xcode, then **Distribute App → TestFlight & App Store**.

## How it's put together

```
Shared/          Models, storage, link parsing, previews: used by both the app and the extension
ReelNotes/       The app: folders, board list, moodboard canvas, note editor, reel viewer
ShareExtension/  The "Share → Reel Notes" sheet
Config/          Bundle identifier
```

Everything is stored on the phone as JSON in a shared App Group folder. The share extension drops new boards into an inbox, and the app picks them up as soon as you open it. Previews come from Apple's LinkPresentation framework, the same thing Messages uses for link previews. The reel viewer uses Instagram's public embed page, so you don't need to log in.
