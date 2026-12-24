# Changelog

## Unreleased

- `Zonex.search_target/2` resolves exact cities such as Indianapolis,
  Louisville and Kyiv and regional names such as Pohnpei Time and Chuuk
  Time. It honors matching preferred IDs and leaves broad searches such
  as PT, PDT and Pacific Time to the group representative.

## 0.12.0

- `Zonex.list_groups/2` includes both seasons' names and abbreviations in
  search terms for seasonal clocks. `search_member_ids` maps each term to
  all contributing member IDs so a search can select a specific location.
- Group Yellowknife with Inuvik, Kuala Lumpur with Kuching and Majuro with
  Kwajalein when their clocks agree. Searching or preferring these aliases
  now targets the regional choice without hiding Alberta, Singapore or the
  Gilbert Islands.

## 0.11.0

- `Zonex.list_groups/2` returns each representative with its members and
  localized search terms. Both picker functions accept geographic aliases
  in `:preferred`.
- Both picker functions now default to Anchorage, Guatemala, Mexico City,
  Puerto Rico, Athens and Lisbon instead of Juneau, Belize, Bahía de Banderas,
  Barbados, Bucharest and the Canary Islands, respectively.
- Distinguish Hawaii Time from Aleutian Time and Samoa Time (Apia) from
  American Samoa Time in English pickers. Use Australian Central Western Time
  for Eucla and Manitoba Time for Winnipeg.

## 0.10.0

- Pass `:until` to `Zonex.list_representative/2` to keep locations separate
  when their UTC offsets diverge before the end of a scheduling window.
- `Zonex.list_representative/2` now keeps Los Angeles and Tijuana together
  when Vancouver switches to permanent UTC−7. Los Angeles remains the default.

## 0.9.0

### Breaking changes

Zonex no longer depends on Timex. `Zonex.Zone.zone` now holds a
`Zonex.Period` instead of a `Timex.TimezoneInfo`.

- Use `canonical_name` on the outer zone in place of `full_name`. It preserves
  IANA identifiers such as `Etc/GMT` and `Etc/GMT+5`, which Timex returned as
  `Etc/UTC` and `Etc/GMT-5`, respectively.
- Replace `offset_utc` and `offset_std` with `utc_offset` and `std_offset`.
  Both are in seconds. The outer `offset` still gives their sum.
- Read `from` (inclusive) and `until` (exclusive) as UTC `DateTime` values
  instead of local time tuples. Unbounded periods still use `:min` and `:max`.
- Use the outer `abbreviation` for display. The period's `abbreviation` comes
  directly from Tzdata and can differ from the regional label.

If your application relied on Timex to set Elixir's time zone database,
add this to your application configuration:

```elixir
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase
```

### Added

- `Zonex.list_locations/2` lists all canonical geographic zones plus UTC.
  Geographic zones now include an `exemplar_city` even when CLDR omits it.
- `Zonex.canonical_name/1` resolves an IANA identifier or alias without
  requiring an instant or locale.
- `Zonex.list_representative/2` returns one canonical location per regional
  time zone plus UTC. Use `:preferred` to choose locations within groups.
  Changing the display locale keeps the same identifiers and order.
- `Zonex.get/2` and `Zonex.get/3` preserve the requested alias in `name`
  and use local display names when available, falling back to the canonical
  zone. `canonical_name` identifies the source of the clock rules.
  `get_canonical` and `list_canonical` still return canonical zones.
- The optional `Zonex.Localization` CLDR provider adds localized territory
  names and formatting patterns. Existing backends can distinguish schedules
  in translated names using cities without adding the provider.
- Zonex bundles IANA 2026f for [offline use](README.md#using-the-bundled-iana-database).
  The snapshot is opt-in. By default, Zonex uses your active Tzdata release.

### Changed

- `generic_long_name` distinguishes zones with different clock schedules
  across the Americas, Australia and the Eastern European time group. For
  example, Phoenix uses “Arizona Time” while Denver keeps “Mountain Time”.
  Regional abbreviations apply across locales.
- Starting November 1, 2026, Los Angeles uses “Pacific Time (US)” and keeps
  seasonal PST/PDT. Four Canadian zones that skipped the fall clock change
  use these year-round English names and abbreviations:
  - Vancouver: Pacific Time (British Columbia), PCT
  - Edmonton: Alberta Time, ABT
  - Inuvik: Northwest Territories Time, NTT
  - Winnipeg: Manitoba Standard Time, MBT
- Fixed regional abbreviations apply only when the active Tzdata
  rules match the permanent offset. For example, Winnipeg keeps seasonal
  CST/CDT with 2026d and uses MBT with 2026f.
- Magallanes and Aysén use distinct names and the abbreviation UTC−3.
  Santiago uses CLT/CLST. From September 20, 2026, Casablanca and El Aaiún
  use Morocco Time and Western Sahara Time, respectively. They display GMT
  under permanent GMT rules and keep Tzdata's abbreviations under seasonal rules.
- English labels now include Algeria Time, Tunisia Time, Libya Time,
  Kaliningrad Time and Troll Station Time. These zones keep Tzdata's
  abbreviations, including Troll Station's seasonal +00/+02.
- Zonex resolves CLDR aliases for renamed IANA zones such as `Asia/Kolkata`
  and `Europe/Kyiv` to find localized names, territories and Windows mappings.
  English fallback names cover Palmer Land and Ürümqi.
- Unicode CLDR 49 metazone and Windows mappings correct names in Mexico,
  Jordan, Syria and Kazakhstan. Update `ex_cldr` for newer translations,
  including those for Kazakhstan and Greenland.

### Performance

- Zone lookups and lists now index identifiers once per Tzdata release and
  reuse the clock lookup to determine daylight saving time.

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
