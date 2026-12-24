# App Store Connect setup

One app record covers iPhone, iPad and Mac. Fill in the shared fields here once, then use the two listings:

- [app-store/listing.md](app-store/listing.md): iPhone and iPad
- [mac-store/listing.md](mac-store/listing.md): Mac

The support and privacy links only work once this folder is on `main`.

## 1. Create the record
**Apps → + → New App**

| Field | Value |
|---|---|
| Platforms | iOS **and** macOS |
| Name | `STRATA 2062` (if it's taken, try `STRATA 2062: Orbital Racing`) |
| Primary language | English (U.K.) |
| Bundle ID | `net.aieat.strata2062` |
| SKU | `strata2062` |
| User access | Full |

## 2. App Information

| Field | Value |
|---|---|
| Subtitle | `Futuristic racing into orbit` |
| Primary category | Games, with subcategories **Racing** and **Action** |
| Secondary category | Leave empty |
| Content rights | Yes, it contains third-party content, and you have the rights (ElevenLabs audio, Poly Haven CC0 scans) |
| License agreement | Apple's standard one |

## 3. Age rating
Answer **None** or **No** to everything. In particular:

| Question | Answer | Why |
|---|---|---|
| Violence, all kinds | None | Cars get damaged; nobody is shown hurt |
| Gambling, simulated gambling, contests | None | Prize money is won by racing, never by chance |
| Loot boxes | No | Cars and paint have fixed prices in credits earned by playing |
| Messaging, user content, social media, web access, ads | No | The game is offline and single-player |
| Parental controls, age checks | No | There are none |
| Made for Kids | No | Choosing it adds stricter rules |

These answers should give the lowest rating, 4+. App Store Connect shows the result before you save.

## 4. App Privacy

| Field | Value |
|---|---|
| Privacy policy URL | `https://github.com/AieatAssam/cyber-race/blob/main/store/PRIVACY.md` |
| Do you or your partners collect data? | **No, we do not collect data from this app** |

Then press **Publish**. This was checked against the code: the game has no networking at all.

## 5. Pricing and Availability

| Field | Value |
|---|---|
| Price | Free (0.00) |
| Availability | All countries. See the China mainland note below |
| Apple Vision Pro | Untick. The game hasn't been tested on it |
| iPhone and iPad app on Mac | Untick if it's offered. The Mac has its own version |

**China mainland:** answer **No** to the generative AI and encrypted messaging declarations. The game has neither. Games are also asked for a Chinese game approval number (ISBN), and some apps for an ICP filing number. Apple's help pages don't say whether a free offline game is exempt. Leave China mainland ticked and see what App Store Connect asks for. If it insists on a number you don't have, untick China mainland and release everywhere else.

## 6. Business and compliance
- **Agreements:** accept the free apps agreement under **Business**. Tax and bank details are only for paid apps.
- **EU trader status:** you have to declare it even for a free app. Apple says a hobbyist with no commercial aim may not count as a trader, but the choice is yours to make. Traders must publish an address, phone number and email.
- **Encryption:** already answered inside the builds, so you shouldn't be asked.
- **Accessibility labels:** optional. Leave them for later; each needs testing on a device first.

## 7. TestFlight
Builds arrive after each push to `main`, once the signing secrets are set. Create an internal group, add yourself and install through the TestFlight app. Internal testing doesn't need a public listing.

## 8. Submit
On each version page, fill in the listing, pick a build and press **Add for Review**. iOS and macOS are reviewed separately. **The version number must match the build**: App Store Connect starts at 1.0, but builds are numbered by date, such as 2026.12.23.

## Replacing the screenshots
Refresh them after visual changes with [tools/store_shots.gd](../tools/store_shots.gd). Its first lines show the command. They come from the real game on a Mac, using the graphics features an iPhone or iPad starts with, but at full render resolution, which is sharper than the default there. The iPhone frames leave room for the camera cutout. App Store Connect accepts at most ten per size, as JPEG or PNG without transparency.
