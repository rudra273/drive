# Drive Odyssey: Play Console steps

Do these from top to bottom. Tick each box when done.
Checked against Google's help pages on December 26, 2026. Button names can differ a little on your screen.

**You do these yourself:** sign in, accept terms and declarations, choose and type passwords.

## Where it stands (December 30, 2026)

Version 1.0.0 (code 1) went to **Closed testing - Alpha** on December 26, with testers on email lists. 1.1.0 (code 2) and 1.2.0 (code 3) were uploaded too. Part A is behind you.

**To send out 1.3.0 (code 4):**
- [ ] Run `tools/release.sh builds/play-store-1.3.0/drive-odyssey-1.3.0.aab` with the same upload key as before.
- [ ] **Test and release > Testing > Closed testing > Alpha > Manage track > Create new release**. Upload `builds/play-store-1.3.0/drive-odyssey-1.3.0.aab` and paste the release notes from `LISTING.md`.
- [ ] **Store listings**: replace the full description, the app icon, the feature graphic if you like the new one, and the screenshots.
- [ ] Send both for review. Testers get 1.3.0 as an update. They must stay joined: the 14 days count how long at least 12 people have been opted in without a break, not which version they have.
- [ ] After the 14 days: Part D, last step, then Part E.

## What is ready

| Item | Google's rule | Ours | Ready? |
|---|---|---|---|
| App name | 30 characters max | 13 | Yes |
| Short description | 80 max | 78 | Yes |
| Full description | 4,000 max | 2,478 | Yes |
| Release notes | 500 max | 400 | Yes |
| Icon | 512 x 512, 32-bit PNG | `icon_512.png` | Yes |
| Feature graphic | 1024 x 500, no transparency | `feature_graphic_1024x500.png` | Yes |
| Phone screenshots | 2 to 8, 16:9, up to 8 MB each | 8 new ones at 1920 x 1080, up to 4 MB | Yes (retaken December 28 for version 1.2.0) |
| Privacy policy page | Public web page | Live and opens without sign-in | Yes |
| Privacy policy inside the game | Google asks for a link or text in the app too | Settings > Privacy, with a link to the page | Yes |
| Android version | Must target API 36 | 36 | Yes |
| Permissions | | Only vibration (checked in the current test APK) | Yes |
| Download size | 500 MB max for the main part | About 190 MB per phone (from the 1.1.0 test build; check the number Play Console shows) | Yes |
| App file (`.aab`) | Signed bundle | `builds/play-store-1.3.0/drive-odyssey-1.3.0.aab` | Yes (built December 30) |

## Part A: You can do this now

### 1. Check your account
- [ ] Open https://play.google.com/console and sign in.
- [ ] On **Home**, finish any verification tasks shown there. New personal accounts must also confirm a real Android phone (Android 10 or newer) with the Play Console phone app.
- [ ] Open **Manage account > Account details**. Note if the account type is **Personal** or **Organization**, and the date it was made.

Why it matters:
- **Personal, made after November 13, 2023:** you need a closed test with at least 12 people for 14 days in a row before public release (Part D).
- **Organization:** that 12-person rule does not apply. Google asks for a D-U-N-S number, which is free.
- Google suggests an Organization account for a business. If ROSMOX is a registered business, decide this before you go further.
- Google shows some verified account details, such as your legal name, on Google Play. Check what will be public.

### 2. Create the app
Click **Create app** and enter:

| Field | Enter |
|---|---|
| App name | `Drive Odyssey` |
| Package name | `com.driveodyssey.game` (check every letter; it is permanent after the first upload) |
| Default language | English (United States) |
| App or game | Game |
| Free or paid | Free (**your decision**; a free app can't become paid later) |
| Contact email, if asked | `admin@rosmox.com` |

- [ ] Read the declarations and Play App Signing terms. Tick them only if you agree.
- [ ] Click **Create app**.

### 3. App content forms
Go to **Monitor and improve > Policy and programs > App content**. Do them in this order, because Target audience needs the first three.

**Privacy policy.** Paste:
```
https://www.rosmox.com/products/drive-odyssey/privacy-policy
```

**Ads:** `No, my app does not contain ads`

**Sign-in details (also called App access):** all parts of the app work without special access. There is no login.

**Content rating**
- Email: `admin@rosmox.com`
- Category: Game
- Answer the questions like this. The exact words appear only inside the form, so stop and ask if a question is not covered here.

| Question is about | Answer | Why |
|---|---|---|
| Violence, blood, weapons | No | You only drive. No fighting, weapons or injuries. Cars can bump each other. People wait at bus stops, ride the coach and sit in grandstands; nobody can be hurt |
| Scary content | No | None |
| Sexual content or nudity | No | None |
| Bad language | No | None |
| Tobacco or drugs | No | None found in the game |
| Alcohol | **Read the question first** | The game has bar signs in the city and a pub building in the countryside, but nobody drinks. If it asks about drinking or using alcohol: No. If it asks about **any** mention or reference: Yes, the mildest choice |
| Gambling, real or pretend | No | None |
| Users talking or sharing content | No | No chat, accounts or online play |
| Sharing location | No | The game never reads location. Its map shows only the game world |
| Buying digital items | No | No purchases |

Read the summary before you click **Submit**. Your answers decide the rating.

**Target audience: your decision.**
- Suggested: **13-15, 16-17 and 18 and over**. Do not tick the groups under 13.
- Why: the game suits teens and adults. Choosing under 13 adds Google's Families rules.
- Note: some countries also count ages 13 to 17 as children, and then the Families rules can apply. The game has no ads and collects no data, which helps. Choosing only **18 and over** is the most cautious option.
- If asked whether the store page may appeal to children by accident: suggested answer is No. The art is realistic, with no cartoon characters.

**Data safety**
- Does your app collect or share any of the required user data types? **No**
- Why: the game has no internet permission. Settings, best laps and ghost laps stay on the phone. Tilt readings are used live and not saved. Google says data used only on the phone does not need to be listed.
- Preview should say no data is collected and no data is shared.

**Advertising ID** (if shown): **No**. The game has no ad code and no `AD_ID` permission.

**Government apps:** No.

**Financial features:** `My app doesn't provide any financial features`

**Health apps:** no health features.

**News** (if shown): No.

- [ ] All forms saved.

### 4. Category and contact
Go to **Grow users > Store presence** and open the store settings.

- [ ] Category: **Racing**
- [ ] Tags: up to 5. Pick only clear matches, such as Racing, Car racing and Simulation, if offered.
- [ ] Email: `admin@rosmox.com`. Website: `https://www.rosmox.com`. Google shows both publicly. Phone is optional here; leave it empty unless you want it public.

### 5. Store listing text and pictures
Go to **Grow users > Store presence > Store listings**.

- [ ] Copy the app name, short description and full description from `LISTING.md`.
- [ ] App icon: upload `store/icon_512.png`
- [ ] Feature graphic: upload `store/feature_graphic_1024x500.png`
- [ ] Video: leave empty. It is optional.
- [ ] Phone screenshots: upload the 8 files in `store/screenshots/`, in number order.
- [ ] Save as draft.

## Part B: Before the final app file

- [x] New steering wheel, pedals and speedometer finished.
- [ ] You have played 1.3.0 and approve it.
- [x] Privacy policy added inside the game: Settings > Privacy.
- [x] 8 screenshots retaken for 1.2.0, and 9 pictures without buttons in `store/screenshots_pictures/`.
- [ ] Play takes at most 8. Suggested for 1.3.0, in this order: `screenshots_pictures/3_desert_buggy`, `screenshots_pictures/5_grand_prix`, `screenshots/1_night_city`, `screenshots_pictures/7_hill_bus`, `screenshots_pictures/8_snow_car`, `screenshots/4_forest_bike`, `screenshots_pictures/9_country_car`, `screenshots/8_cockpit`.

| # | Shot | Picture description (alt text) |
|---|---|---|
| 1 | Night City | Red supercar driving down a lit city street at night |
| 2 | Desert Canyon, race | Red supercar chasing rival buggies on a desert road |
| 3 | Snow Mountains, village | Red supercar in a snowy village below tall mountains |
| 4 | Forest Trails | Motorcycle on a road through a pine forest |
| 5 | Hill Town | Touring coach on a steep, winding hill road |
| 6 | Tropical Island | Blue supercar on a jungle road with palm trees |
| 7 | Desert Canyon | Desert buggy with a red flag on a desert road |
| 8 | Night City, cockpit | View from the driver's seat in the city at night |

## Part C: Build and test the app file

- [ ] In Terminal, in the game folder, run `tools/release.sh`. The first time, you choose the upload key password. Do not share it with anyone, including Claude.
- [ ] Back up the key file `~/.android/drive-odyssey-upload.keystore` and the password outside this Mac. If you lose the key, Google can reset it, but that causes delay.
- [ ] Go to **Test and release > Testing > Internal testing** and click **Create new release**.
- [ ] Upload `builds/play-store-1.3.0/drive-odyssey-1.3.0.aab`. Paste the release notes from `LISTING.md`.
- [ ] Check that the only permission listed is vibration. If you see more, stop and ask.
- [ ] On the **Testers** tab, add your own Google email. Open the shared link on your phone, install the game and play it.

An internal test allows up to 100 people. It does **not** count toward the 12-person rule.

## Part D: Closed test (new personal accounts only)

Organization accounts, and personal accounts made before November 13, 2023, can skip to Part E.

- [ ] Find 15 to 20 people with Android phones. You need 12, so extra people protect you if some leave.
- [ ] Go to **Test and release > Testing > Closed testing > Manage track**. Add their Google emails, choose countries, add the app file and send it for review.
- [ ] Send testers the link. Each person must join and stay joined for **14 days in a row**. Anyone in the internal test must leave it first.
- [ ] Ask them to play all nine places. Write down their feedback and what you fixed; Google asks about both.
- [ ] After 14 days, open **Dashboard** and click **Apply for production**. Review usually takes 7 days or less.

## Part E: Go public

- [ ] **Test and release > Production**: choose countries and create the release.
- [ ] Your decision: free games also appear on Google Play Games on PC by default. The game has not been checked there.
- [ ] Read everything once more, then start the rollout. This makes the game public.

If you later add ads, analytics, accounts, purchases or online play, update the privacy policy and these forms first.

## Google's pages
- [Create and set up your app](https://support.google.com/googleplay/android-developer/answer/9859152)
- [Testing rules for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Account types](https://support.google.com/googleplay/android-developer/answer/13634885)
- [Icon, graphic and screenshot rules](https://support.google.com/googleplay/android-developer/answer/9866151)
- [App content forms](https://support.google.com/googleplay/android-developer/answer/9859455)
- [Content rating](https://support.google.com/googleplay/android-developer/answer/9859655)
- [Target audience](https://support.google.com/googleplay/android-developer/answer/9867159)
- [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469)
- [User data and privacy policy rules](https://support.google.com/googleplay/android-developer/answer/10144311)
- [Android version rules](https://support.google.com/googleplay/android-developer/answer/11926878)
