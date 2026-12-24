# Stasis guide

Stasis turns your iPhone into a quiet one: only the apps you choose, the web as open or closed as you like, and nothing that can be talked back into it on a bad day. It runs on your Mac. There's no account, no subscription, and no server; everything stays between your Mac and your phone.

A Stasis phone isn't a punishment. It's a phone that only does what you picked, with calls, texts, maps, music, Find My, and whatever else you keep working exactly as usual.

## What you need

- A Mac with macOS 14 or later.
- **Apple Configurator**, free from the Mac App Store. Open it once and choose **Apple Configurator › Install Automation Tools**. Stasis uses those tools to talk to the phone.
- **Your iPhone** and its cable. Setting it up erases the phone so it starts empty, with only what you choose. Photos, messages, and contacts come back from iCloud when you sign in.
- About 45 minutes.
- Your Apple Account, to sign in on the phone and download apps.

## 1. Choose what stays

Open Stasis.

- **Start** offers bundles to begin from: Most Minimal, Essentials, Productivity, and No Social Media. Pick the closest one, then change anything.
- **Apps** has two modes. **Keep only these** hides everything except the apps you keep (Settings always stays). **Remove these** keeps the phone as it is minus the apps you name, and locks the App Store so they can't come back. Search the App Store here to add apps like your bank or a podcast player.
- **Web** sets how much of the web is reachable:
  - **Off**: no Safari. Links inside apps open only the sites you list.
  - **Allowed sites**: Safari opens only the sites you list.
  - **Filtered**: the normal web, minus adult content and the sites you block.
  - **Open**: no web limits.
- **Touches** adds a line to the lock screen (contact details, or a phrase you like) and turns off the red badges on everything except Phone, Messages, and FaceTime.

The phone on the left is a live preview. Drag icons to set where they start, or turn on **Dock only** for an empty first page with everything else in one folder.

## 2. Set up the iPhone

The first time you open Stasis, a short welcome explains all this and helps you install Apple Configurator's tools. You can see it again from **Help › Welcome to Stasis**.

Plug the phone in and click **Set Up iPhone…** at the bottom of the window. Stasis takes you through seven steps. Each one says what to do **on your Mac** and **on your iPhone**, and waits until it's done:

1. **Get ready.** Stasis checks that Apple Configurator's tools are installed (and shows you how if they aren't), and makes your *Stasis key*: the file on this Mac that lets it manage the phone. Set up Stasis on another Mac before? Restore that key instead.
2. **Connect your iPhone.** Plug it in, unlock it, and tap **Trust** if it asks.
3. **Save what matters.** Because the phone starts empty after the erase, only data synced to iCloud (or app accounts) comes back automatically (see the full [data & backup guide](BACKUP.md) for every detail):
   - In **Settings › your name › iCloud › See All**, turn on what you want back (**Photos**, **Messages in iCloud**, **Contacts**, **Notes**, **Health**, **Passwords & Keychain**, **iCloud Drive**) and let uploads finish on Wi-Fi. *(Watch out if you're on the free 5 GB iCloud tier—if Photos or Messages in iCloud are off, copy photos to your Mac first.)*
   - Move any notes or files stored under **On My iPhone** into **iCloud**.
   - Check apps and devices that don't use iCloud Sync: back up **WhatsApp** (*WhatsApp › Settings › Chats › Chat Backup*), back up or transfer **Signal** (no iCloud backup), sync or export **authenticator codes** and work/bank 2FA tokens, transfer any **Apple Wallet transit cards**, and **unpair an Apple Watch** in the Watch app first so it backs up cleanly.
   - **Recommended: make an encrypted Mac backup before erasing.** In Finder, select your iPhone, choose **Back up all of the data on your iPhone to this Mac**, tick **Encrypt local backup** (so Health, saved passwords, and Wi-Fi settings are included), click **Back Up Now**, then open **Manage Backups…**, right-click the backup, and choose **Archive**. If you ever undo Stasis, restoring this backup brings your old phone back intact (iCloud only keeps your latest backup, which becomes the Stasis phone's within a day).
4. **Erase your iPhone.** On the phone: Settings › General › Transfer or Reset iPhone › Erase All Content and Settings. If it asks about your eSIM, **keep it** so your phone number keeps working. Stasis moves on by itself when the phone shows **Hello**.
5. **Link it to this Mac.** Leave the phone on **Hello** and click **Link iPhone**. It takes about a minute. Stasis sets the language and region from your Mac and skips setup screens you don't need (restoring a backup, Screen Time, Siri, tours). **Only connect to this Mac** is on by default (see [below](#only-connect-to-this-mac)).
6. **Set up your iPhone.** Go through the few setup screens left: Wi-Fi, Face ID and passcode, and your Apple Account, which starts bringing back your iCloud photos, messages, and contacts. Each App Store app you chose shows up on the Home Screen as a **Get** icon: tap it, then Get in the App Store. Stasis ticks each app off as it lands and removes its Get icon. Check that Find My is on.
7. **Lock it.** Click **Lock iPhone**. Stasis puts your choices on the phone. Then back up your Stasis key when it asks.

## 3. Keep the card

If the web isn't Open, locking gives you an **emergency code**. Click **Print Card…** for a wallet-size card to cut out, or **Save to iCloud Drive** for a copy in iCloud Drive › Stasis. You can reprint the newest card any time with **File › Print Stasis Card…**.

In an emergency: on the iPhone, open **Settings › General › VPN & Device Management › Stasis · Web**, tap **Remove Profile**, and enter the code. The web opens right away, with no restart. Everything else stays as it was. The next time you lock from your Mac, the web closes again and you get a new code, so print a new card then.

Keeping the code in iCloud Drive makes it reachable from the phone if you kept the Files app. That's your call; paper keeps it a deliberate step.

## Living with it

- **The home screen is yours.** Stasis sets where icons start, then leaves it alone: move them, add widgets, tint icons, change the wallpaper.
- **Widgets.** iOS doesn't let Stasis clear the widgets to the left of your first page. Swipe right on the first page and long-press to remove any you don't want, including leftovers from apps that are now hidden.
- **Deleting apps** is off while the App Store is locked, because the phone couldn't get them back. Moving icons and **Remove from Home Screen** still work.
- **Find My** stays on, and the phone keeps working normally for calls, texts, and everything you kept.

## Changing things later

Plug the phone into the Mac that set it up, make your changes, and click **Apply Changes**. If you added App Store apps, Stasis opens the App Store just long enough to install them with the same Get icons, then locks again. Your home screen arrangement is only changed if you changed it in Stasis.

## Stopping

Plug the phone in and click **Stop Using Stasis…**. You get two choices, each with step-by-step directions:

- **Take a break** turns off every Stasis limit in one click. Your apps, photos, and settings stay, and the phone stays linked to this Mac, so **Lock iPhone** turns Stasis back on without erasing.
- **Remove Stasis completely** returns it to an ordinary iPhone with no link to this Mac, in four steps: turn off the limits, back up, erase the phone (keeping your eSIM), then set it up from **Hello** and restore a backup—either your latest iCloud backup, or the archived encrypted backup on your Mac from before Stasis to get your old phone back exactly as it was (including Health data and saved passwords). Erasing is the only way to unlink an iPhone from the Mac that set it up.

## Your Stasis key

Your Stasis key (Apple calls it a *supervision identity*) lives in `~/.stasis` on your Mac. Without it, the only way to change the phone is to erase it and start over.

- **Back up**: **File › Back Up Stasis Key…** saves a password-protected `.p12` file. Keep it, and its password, somewhere apart from this Mac (iCloud Drive or a USB stick). Apple Configurator can read it too.
- **Restore**: on a new Mac, choose **File › Restore Stasis Key…**, or the restore link on the first setup step. Plug the phone in and Stasis recognizes it as yours, no erase needed.

## Only connect to this Mac

Any computer a phone trusts can remove Stasis's limits. With this setting on, the phone trusts only the Mac that holds its key, so nobody can undo Stasis with a borrowed laptop. The trade-off: no Finder backups or syncing with other computers. iCloud Backup isn't affected by Stasis.

## What iOS still shows

Some leftovers can't be removed by any setting. None of them lead anywhere:

- The share sheet may still offer Mail (it opens Add Account) and Books (it does nothing).
- In Remove these mode, App Store search can list the removed apps, but they won't open.
- App sign-in windows (like Google's) work even when the web is off, but they can't browse anywhere else.

## Troubleshooting

- **"Apple Configurator's tools are missing"**: in Apple Configurator, choose Apple Configurator › Install Automation Tools. The first setup step shows each click.
- **Setup stops with an Activation Lock message**: unlock the phone with its old passcode or Apple Account when it asks, then continue.
- **The phone doesn't appear**: unlock it and tap Trust. With Only connect to this Mac on, only the Mac holding its key can see it.
- **Stasis says the iPhone was set up by another Mac**: it was set up with a different Stasis key. Restore that key's backup, or erase the phone and set it up again.

## Command line

The `stasis` tool does the same work from Terminal:

```
stasis bundles                            # list starter bundles
stasis init --bundle essentials my.stasis # start a config file
stasis build my.stasis                    # write profiles without touching the phone
stasis apply my.stasis                    # lock the connected iPhone
stasis status
stasis release                            # remove every Stasis profile
stasis identity backup ~/stasis.p12       # also: create, restore, check
```
