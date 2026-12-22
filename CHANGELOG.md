# Changelog

## Unreleased

- Distinguish English `generic_long_name` values for zones with different
  clock schedules across North America, Central America, the Caribbean,
  Australia and the Eastern European time group. For example, Phoenix now
  uses “Arizona Time” while Denver keeps “Mountain Time”. Seasonal names
  and abbreviations are unchanged by these qualifiers.
- Use Algeria Time, Tunisia Time, Libya Time, Kaliningrad Time and Troll
  Station Time in English from the start of each zone's current clock rules.
  Keep Tzdata's abbreviations, including Troll Station's seasonal +00/+02.
- Distinguish Magallanes and Aysén from seasonal Chile Time in English.
  Santiago uses CLT/CLST. Casablanca and El Aaiún use Morocco Time and
  Western Sahara Time with GMT from September 20, 2026.
- Resolve renamed IANA zones such as `Asia/Kolkata` and `Europe/Kyiv`
  through CLDR's aliases for localized names and Windows mappings. Keep
  the IANA identifiers and offsets. Add English fallback names for Palmer
  Land and Ürümqi when the locale data has no name.
- Update metazone and Windows mappings to Unicode CLDR 49. This corrects
  names in Mexico, Jordan, Syria and Kazakhstan. Update your `ex_cldr`
  dependency for newer translations, including Kazakhstan and Greenland.
- Distinguish Vancouver, Edmonton, Inuvik and Winnipeg in English from
  their first skipped clock change on November 1, 2026. Los Angeles uses
  “Pacific Time (US)” as its generic name and keeps seasonal PST/PDT.
- Bundle IANA 2026f for offline use. See the README for how to opt in
  without waiting for Tzdata's first automatic update.

## 0.8.0

- Add `Zonex.observes_dst?/2`, which determines if a zone observes
  daylight saving time at any point during a calendar year. The `dst`
  field on `Zonex.Zone` is still whether daylight saving time is in
  effect at a given instant.
- Fix `dst` and the current metazone names for zones that Tzdata
  describes with negative DST. For example, Europe/Dublin reported
  `dst: true` and "Irish Standard Time" in winter, and now does so in
  summer, matching CLDR.

## 0.7.2

- Store parsed metazone and Windows zone data in `:persistent_term`.
  Lookups no longer copy the full dataset out of a GenServer, which
  makes `Zonex.list_canonical/2` about 5x faster.

## 0.7.1

- Resolve legacy Tzdata aliases (e.g. `CET`, `GB`, `Cuba`) in
  `Zonex.get_canonical/3`. These names are still omitted from
  `Zone.aliases` so they do not appear in time zone pickers.

## 0.7.0

- Replace `saxmerl` with `sweet_xml` for parsing CLDR XML

## 0.6.0

- Map the `UTC` time zone identifier to `Etc/UTC`
- Include the name of the unrecognized time zone in error
  thrown when calling `Zonex.get_canonical!/3`

## 0.5.0

- Update `windowsZones.xml` file to include 2022g changes

## 0.4.0

- Fix metazone territories list to only include territories
  for the time zone's current metazone membership

## 0.3.0

- Rename `Zonex.list/2` to `Zonex.list_canonical/2`
- Rename `Zonex.get/3` to `Zonex.get_canonical/3`
- Rename `Zonex.get!/3` to `Zonex.get_canonical!/3`
- Rename Zone `standard` property to `golden`

## 0.2.0

- Add GitHub source URL in mix project config

## 0.1.0

- Initial release
