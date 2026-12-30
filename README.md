# Twitcher

A Garmin Connect IQ widget that shows recent bird sightings near your location.

**[Get Twitcher from the Connect IQ store](https://apps.garmin.com/en-US/apps/9754c4cd-81fc-4ca0-ab39-dc0c2ba8144f)**

Twitcher reads your watch's GPS position and asks eBird what has been reported nearby in the last week. It shows a short list of species, with a crude silhouette for each so you can tell a gull from a wader at a glance. There is a second section for anything locally unusual, which in practice tends to surface passage migrants.

Open a species to see how many were reported, when and where. You can save up to ten species to a notes list, which stays on the watch.

On AMOLED watches, Twitcher opens with a bird photo from whichever continent you are on, a greeting, and a bar showing how good the GPS fix is. The original Venu, the Venu Mercedes-Benz and the D2 Air run older Garmin software, so they show a plain colour instead of the photo.

It does not identify birds. It has no photos of the species it lists, no sound recognition, and no idea what you are actually looking at. It tells you what other people have seen near where you are standing, which is sometimes enough to narrow things down.

## Screenshot

<img width="562" height="563" alt="Screenshot" src="https://github.com/user-attachments/assets/f7bed1a8-9e31-4c7c-812d-e44fd8acb375" />

## Requirements

- A Garmin watch running Connect IQ 3.1 or later, which is roughly anything from 2019 onwards plus a few older models. The main exceptions are the black-and-white Instinct models. The full list is in [manifest.xml](manifest.xml)
- A phone paired via Garmin Connect, since most watches have no internet connection of their own
- A free eBird API key (see below)

## Getting an eBird API key

Twitcher does not ship with an API key. Each user supplies their own, so that usage is attributed correctly and no single key carries the load for everyone.

1. Create a free account at [ebird.org](https://ebird.org) if you do not have one
2. Go to [ebird.org/api/keygen](https://ebird.org/api/keygen)
3. Fill in the short form. For project type choose **General**, and for use case tick **Personal use**
4. Copy the key you are given
5. In the Connect IQ app on your phone, open Twitcher's settings and paste the key in

Keys are usually issued immediately.

## Settings

| Setting | Default | Options |
| --- | --- | --- |
| eBird API key | empty | Required |
| Search radius | 15 km | 1–50 |
| Days to look back | 7 | 1–30 |
| Colour theme | on | AMOLED watches only. Off shows the list in black and white, which uses less battery. The welcome photo stays in colour |
| Touch-friendly list | off | On gives bigger rows. Tap a row to select it, and tap it again to open it |

Changes apply the next time you open Twitcher.

## Using it

Open Twitcher from the glance loop or the apps list. The glance shows the top species from your last visit.

| Button | On the list | On a species |
| --- | --- | --- |
| **UP / DOWN** | Moves through the list, rolling round from one end to the other | Switches between the two buttons |
| **START** | Opens the highlighted species | Presses the highlighted button |
| **MENU** (hold UP on five-button watches) | Refreshes the list, including a new GPS fix | Adds the species to your notes, or removes it |
| **BACK** | Closes Twitcher | Goes back |

On a touchscreen, swipe to scroll and tap to open the highlighted species.

**NOTES** is the last row of the list, and START opens it. Each note keeps the count, date and place of the sighting you saved, and does not update afterwards. **CLEAR ALL**, below your notes, removes every one of them. It asks first: press START again to confirm, or BACK to keep them.

Twitcher starts with the last position your watch knew, so the list appears quickly. If the GPS then finds you somewhere else, the list loads again by itself.

A watch with no position to start from has to wait for a fix, which may take a few seconds outdoors and considerably longer indoors. After about a minute without one it stops looking, and MENU tries again.

## Diet Twitcher

Ten watches give a widget only 64 KB of memory, and the full version does not fit. They get Diet Twitcher instead: same taste, fewer bytes.

- Descent G1
- Enduro
- fēnix 5, 5S, 6 and 6S
- Forerunner 55 and 245
- Venu Sq
- vívoactive 3

It does everything the full version does on a watch without an AMOLED screen, except that the touch-friendly list moves a row at a time instead of scrolling smoothly. There is nothing to choose or install separately, because the store sends each watch the right one. The Music and Pro versions of these watches have more memory, so they get the full version.

## Known limitations

The species silhouettes are matched on keywords in the common name, so they are approximate and occasionally wrong. Anything unrecognised gets a generic bird. The keyword lists cover Britain, North America and Australia reasonably well and are thinner elsewhere. Additions are welcome.

Only confirmed sightings are shown, which means recent records awaiting review are filtered out. This makes the list shorter but more trustworthy.

Watches limit how large an API response can be, so the list is capped at ten nearby species and eight unusual ones, well below what eBird would return.

The welcome photo is chosen by drawing rough boxes on a map, so places near a boundary can get a neighbouring continent's bird. North Africa and the Middle East count as Europe, for example. Until the watch has a position, it shows the North American one.

## Building from source

You will need the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/) and the Monkey C extension for VS Code.

```
git clone https://github.com/waaGB/twitcher.git
```

Open the folder in VS Code, then use `Monkey C: Build for Device` or press F5 to run in the simulator.

`monkey.jungle` decides which watches get Diet Twitcher (`TwitcherViewDiet.mc`) and which get the full version (`TwitcherView.mc`).

To test on a real watch, copy `bin/Twitcher.prg` to `GARMIN/APPS` on the device. On macOS you will need something like [OpenMTP](https://openmtp.ganeshrvel.com) to browse the watch, since macOS does not support MTP natively. Sideloaded apps have no settings screen, so put your API key in `resources/settings/properties.xml` as the default value for local testing, and take it out again before you commit.

## Data and privacy

Twitcher collects nothing, and sends nothing anywhere except eBird. Requests contain your coordinates, rounded to four decimal places, and your own API key. Your notes and the species shown in the glance are stored on the watch and go nowhere else. There is no analytics, no account, and no server in between.

## Credits

Bird observation data comes from [eBird](https://ebird.org), run by the Cornell Lab of Ornithology. eBird's data is contributed by tens of thousands of volunteer birdwatchers. If you find this useful, consider [submitting your own checklists](https://ebird.org/submit).

### Welcome photos

The welcome photos come from Wikimedia Commons. They have been resized for the watch, and Twitcher crops them to fit the screen and darkens the lower part behind the text.

| Shown in | Photo | Photographer | Licence |
| --- | --- | --- | --- |
| North America | [Killdeer, Hammonasset Beach State Park](https://commons.wikimedia.org/wiki/File:20250321_killdeer_hammonasset_beach_sp_PD202810.jpg) | Paul Danese | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| South America | [Andean condor, male in flight, Farellones](https://commons.wikimedia.org/wiki/File:Andean_condor_%28Vultur_gryphus%29_male_in_flight_Farellones.jpg) | Charles J. Sharp | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| Europe | [Red-footed falcon, female, Slovenia](https://commons.wikimedia.org/wiki/File:Red-footed_Falcon_fem_-_Slovenia_5P5A9320.jpg) | fveronesi1 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| Africa | [Lilac-breasted roller in flight in Etosha National Park](https://commons.wikimedia.org/wiki/File:005_Lilac-breasted_roller_in_flight_in_Etosha_National_Park_Photo_by_Giles_Laurent.jpg) | Giles Laurent | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| Asia | [Bar-headed goose at Koothakulam](https://commons.wikimedia.org/wiki/File:Bar_headed_goose_at_koothakulam_08.jpg) | Tonynirappathu | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| Oceania | [Three Major Mitchell's cockatoos perched](https://commons.wikimedia.org/wiki/File:Lophochroa_leadbeateri_-_Major_Mitchell%27s_cockatoo.JPG) | Rowan.Murphy04 | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| Antarctica | [Adelie penguins in the South Shetland Islands](https://commons.wikimedia.org/wiki/File:Adelie_penguins_in_the_South_Shetland_Islands.jpg) | ravas51 | [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0/) |

## Licence

Everything here except the welcome photos is under the [MIT licence](LICENSE). The resized photos in this repository (`hero_*.jpg` in `resources-photos`) keep the CC BY-SA licences listed above.
