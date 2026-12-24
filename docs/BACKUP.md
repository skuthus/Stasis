# Backing Up & Preserving Your Data

Apple only lets a Mac supervise a **freshly erased** iPhone. Stasis also starts the phone **empty** (rather than restoring a full backup) so you begin with only the apps you chose and none of the old clutter.

That means **anything not synced to iCloud or backed up separately will be erased**. Follow this checklist before clicking **Erase All Content and Settings** so:

1. Everything you want on your Stasis phone comes back cleanly after setup, and
2. You have a complete, archived safety-net backup on your Mac in case you ever want to undo Stasis and restore your phone exactly as it was before.

---

## 1. Sync what you want back on your Stasis phone (iCloud)

When you sign back into your Apple Account after setup, iCloud automatically restores anything synced to it.

On your iPhone:
1. Open **Settings**, tap your **name** at the top, then tap **iCloud › See All**.
2. Turn on everything you want to return automatically:
   - **Photos** (*iCloud Photos*)
   - **Messages in iCloud**
   - **Contacts**, **Calendars**, **Reminders**, **Notes**, **Voice Memos**
   - **Health**
   - **Passwords & Keychain**
   - **iCloud Drive**
3. **Move local-only Apple items into iCloud:**
   - **Notes:** Check for an **"On My iPhone"** folder in Notes (separate from iCloud Notes) and move any notes you care about into iCloud.
   - **Files:** Move anything stored under **Files › On My iPhone** (including Downloads) into **iCloud Drive** or copy it to your Mac.
4. Keep the iPhone plugged in on Wi-Fi until **Photos** and **Messages** finish uploading (check the bottom of the Photos library and *Settings › iCloud › Messages* to confirm syncing isn't paused).

> **On the free 5 GB iCloud tier?** Many people have **iCloud Photos** or **Messages in iCloud** turned off because of the 5 GB limit. Anything not synced to iCloud will **not** appear on the fresh Stasis phone—import your photos to your Mac (using the Photos app or Image Capture) before erasing, and make the encrypted Mac backup in Step 3 below so your full photo/message history stays safe.

---

## 2. Check apps & devices that don't use iCloud Sync

A few common apps and devices keep data locally or require their own backup step before erasing:

- **WhatsApp:** Open **WhatsApp › Settings › Chats › Chat Backup** and tap **Back Up Now** (to iCloud).
- **Signal:** Signal does **not** back up to iCloud. Erasing wipes Signal chat history unless you transfer it to another device or use Signal's in-app backup feature.
- **Telegram:** Cloud chats sync automatically when you sign back in, but **Secret Chats** are device-only and won't transfer.
- **2FA & Authenticator apps:**
  - Confirm cloud sync or export codes for **Google Authenticator**, **Microsoft Authenticator**, **Authy**, or similar apps.
  - Save recovery codes for **work/banking tokens** (**Duo**, **Okta Verify**, **Steam Guard**, banking security keys) that require re-enrollment on a newly set up phone.
- **Apple Watch (if paired):** Open the **Watch** app › **All Watches** › **(i)** › **Unpair Apple Watch** *before* erasing your iPhone. Unpairing creates a fresh Watch backup and avoids a forced Watch reset later.
- **eSIM & Apple Wallet:**
  - When erasing the iPhone, choose **Keep eSIM** so your phone number stays active.
  - Credit/debit cards in Apple Wallet can be re-added from **Previous Cards** with their security code (CVV).
  - For **transit cards** (Suica, PASMO, Clipper, SmarTrip, etc.), remove/transfer them cleanly in Wallet before erasing so balances aren't stranded.
- **Local media & app data:** Anything stored strictly on-device (offline downloads, local audiobooks/podcasts, non-account game saves) should be copied to your Mac or synced first.

---

## 3. Recommended: Make an archived, encrypted backup on your Mac

If you ever decide to undo Stasis and return your iPhone to **exactly** how it was before (all apps, messages, local photos, Health data, settings, and passwords), keep a full backup on your Mac before erasing.

> **Why a Mac backup instead of iCloud Backup?** iCloud only keeps your latest backup—within a day or two, your new Stasis phone overwrites your pre-Stasis iCloud backup. An **archived Mac backup** stays untouched until you delete it.

On your Mac (with your iPhone plugged in and trusted):
1. Open **Finder** and select your iPhone in the left sidebar.
2. Under **Backups**, select **Back up all of the data on your iPhone to this Mac**.
3. Check **Encrypt local backup** and choose a password you will remember (save it in your password manager).
   - *Important:* An **unencrypted** Finder backup leaves out **Health data, Activity history, saved Passwords/Keychain, Wi-Fi credentials, and call history**. Encryption includes all of them.
4. Click **Back Up Now** and wait until the progress bar finishes and the latest backup timestamp updates.
5. Click **Manage Backups…**, right-click the backup you just created, and choose **Archive**. This locks the backup so future backups can't overwrite it.

---

## 4. How to undo Stasis and restore your backup later

Whenever you want your previous iPhone back:

1. Plug your iPhone into the Mac that supervises it, open **Stasis**, and click **Stop Using Stasis… › Remove Stasis completely**.
2. Follow the 4 guided steps (turn off limits, optionally make a fresh backup of anything new since you started Stasis, erase the phone while **keeping your eSIM**, and wait for **Hello**).
3. On the iPhone's **Transfer Your Apps & Data** screen:
   - To restore your **pre-Stasis phone exactly as it was**, choose **From Mac or PC**, open **Finder** on your Mac, select **Restore Backup…**, pick your archived encrypted backup, and enter its backup password.
   - To keep everything from your time on Stasis without Stasis limits, choose **From iCloud Backup** and pick the fresh backup you just made.
4. Leave the iPhone plugged in and on Wi-Fi until your apps and media finish restoring.
