# Zonex [![Hex Docs](https://img.shields.io/hexpm/v/zonex)](https://hexdocs.pm/zonex/readme.html)

An Elixir library for compiling enriched time zone information.

## Installation

Add `zonex` to your list of dependencies in `mix.exs`. You will also need to install and configure the `ex_cldr` library with the `ex_cldr_time_zone_names` plugin, since Zonex requires a CLDR backend for compiling time zone names.

```elixir
def deps do
  [
    {:zonex, "~> 0.8.0"},

    # Additional required dependencies
    {:ex_cldr, "~> 2.33"},
    {:ex_cldr_time_zone_names, "~> 0.1"},

    # ...
  ]
end
```

In your application, configure your CLDR backend module:

```elixir
defmodule MyApp.Cldr do
  use Cldr,
    providers: [
      Cldr.TimeZoneName,
      # ...
    ],
    # ...
end
```

Then, let Zonex know what CLDR backend module to use in your application config:

```elixir
# config/config.exs

config :zonex, cldr_backend: MyApp.Cldr
```

## Choosing a display name

Use `generic_long_name` for a year-round label and `long_name` and
`abbreviation` for the requested instant. In English, Zonex distinguishes
zones with different clock schedules, even if their winter and summer offsets
match. For example, Cairo uses “Egypt Time” and Athens uses “Eastern European
Time” because they change clocks on different dates.

Locations that follow the same schedule can share a label. Store the IANA
`name` for scheduling: rules can change and a display name is not a unique ID.
The original CLDR label is available in `meta_zone.long.generic` when present.

## Canadian time changes in 2026

Starting at 2 a.m. local time on
November 1, 2026, when these regions skipped the usual clock change, English
lookups and lists use the following labels:

| IANA zone | Generic name | Abbreviation |
| --- | --- | --- |
| [America/Vancouver](https://www2.gov.bc.ca/gov/content/governments/celebrating-british-columbia/daylight-saving-time) | Pacific Time (British Columbia) | PCT |
| America/Los_Angeles | Pacific Time (US) | PST or PDT |
| [America/Edmonton](https://www.alberta.ca/albertas-new-time-system-abt) | Alberta Time | ABT |
| [America/Inuvik](https://www.gov.nt.ca/en/newsroom/northwest-territories-ends-seasonal-time-change) | Northwest Territories Time | NTT |
| [America/Winnipeg](https://www.gov.mb.ca/timechange/) | Manitoba Standard Time | MBT |

The Canadian long names match their generic names. Los Angeles keeps
“Pacific Standard Time” and “Pacific Daylight Time”. Other languages still
use CLDR. The nested `meta_zone` and `zone` fields retain the original CLDR
and Timex data, so their names and abbreviations can differ from the display
fields. Tzdata still determines UTC offsets and DST.

## Chile, Morocco and Western Sahara

English display names distinguish the following fixed-offset regions from
Santiago and Lisbon. Earlier instants keep their historical names.

| IANA zone | Display name | Abbreviation | From (UTC) |
| --- | --- | --- | --- |
| America/Punta_Arenas | Magallanes Time | UTC−3 | 2016-12-04 03:00 |
| America/Coyhaique | Aysén Time | UTC−3 | 2025-03-20 03:00 |
| Africa/Casablanca | Morocco Time | GMT | 2026-09-20 01:00 |
| Africa/El_Aaiun | Western Sahara Time | GMT | 2026-09-20 01:00 |

Since the Magallanes split, `America/Santiago` displays Chile Standard Time
(CLT) or Chile Summer Time (CLST). [Chile’s decree](https://www.bcn.cl/leychile/Navegar?idNorma=1225724)
confirms the two fixed-offset regions. [Morocco’s announcement](https://www.cg.gov.ma/fr/node/13036)
sets the return to GMT at 2 a.m. local time.

## Regional names for zones with different clock rules

These English display labels distinguish fixed offsets from European seasonal
time and Troll Station's two-hour clock change from year-round GMT. The dates
mark the start of the current rules in IANA 2026f. Abbreviations come from Tzdata.

| IANA zone | Display name | Abbreviation | From (UTC) |
| --- | --- | --- | --- |
| Africa/Algiers | Algeria Time | CET | 1981-05-01 00:00 |
| Africa/Tunis | Tunisia Time | CET | 2008-10-26 01:00 |
| Africa/Tripoli | Libya Time | EET | 2013-10-25 00:00 |
| Europe/Kaliningrad | Kaliningrad Time | EET | 2014-10-25 23:00 |
| Antarctica/Troll | Troll Station Time | +00 or +02 | 2005-02-12 00:00 |

## Using the bundled IANA database

Zonex includes a 2026f snapshot. If your app already uses current Tzdata
rules, no configuration change is needed. To use the snapshot offline
from the first boot, add this to `config/runtime.exs`:

```elixir
config :tzdata,
  data_dir: Application.app_dir(:zonex, "priv/tzdata"),
  autoupdate: :disabled
```

This pins Tzdata for the entire application. Upgrade the snapshot to get
future rule changes. If you use automatic updates, seed your writable
Tzdata directory with the bundled `release_ets` file instead, keeping any
newer releases. Check the active version with `Tzdata.tzdata_version()`.
