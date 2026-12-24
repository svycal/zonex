# Zonex [![Hex Docs](https://img.shields.io/hexpm/v/zonex)](https://hexdocs.pm/zonex/readme.html)

An Elixir library for compiling enriched time zone information.

## Installation

Add `zonex` to your list of dependencies in `mix.exs`. You will also need to install and configure the `ex_cldr` library with the `ex_cldr_time_zone_names` plugin, since Zonex requires a CLDR backend for compiling time zone names.

```elixir
def deps do
  [
    {:zonex, "~> 0.12.0"},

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
      Zonex.Localization,
      # ...
    ],
    # ...
end
```

`Zonex.Localization` compiles region names and formatting patterns for your
configured locales. Without it, Zonex uses city names to distinguish clock
schedules in languages other than English.

Then, let Zonex know what CLDR backend module to use in your application config:

```elixir
# config/config.exs

config :zonex, cldr_backend: MyApp.Cldr
```

## Looking up a time zone

Use `Zonex.get(name, instant, locale: :en)` to preserve the requested IANA
`name` and show local names when available. `canonical_name` identifies the
zone that supplies the clock rules. Use `Zonex.get_canonical/2` to resolve
an alias to that zone or `Zonex.list_canonical/1` to list zones without aliases.

Store the IANA `name` rather than a display label. Use `generic_long_name`
for a year-round label and `long_name` and `abbreviation` for the requested
instant. Pass `:locale` to override the current CLDR locale.

## Building a time zone selector

For a meeting, use its start time so the offsets reflect the date of the
event. For an account preference, use the current time. Pass the same
instant and locale to every lookup.

### Show one location per regional time zone

Use `Zonex.list_groups/2` for a searchable picker. Pass a saved location
first in `:preferred` to replace the default in its group. For example,
Toronto takes New York's place without adding a second Eastern Time row.

```elixir
groups = Zonex.list_groups(DateTime.utc_now(), locale: :en, preferred: ["America/Toronto"])
eastern = Enum.find(groups, &("Detroit" in &1.search_terms))
eastern.representative.name              # "America/Toronto"
eastern.representative.generic_long_name # "Eastern Time"
Enum.any?(eastern.members, &(&1.name == "America/New_York")) # true
```

Each group starts its `members` list with the `representative`. Members are
`Zonex.Zone` values, including geographic aliases with their own IDs and
labels. An alias joins its regional group when its clock matches throughout
the requested window. Otherwise it stays with its canonical clock. For
example, `preferred: ["Asia/Kuala_Lumpur"]` replaces Kuching in Malaysia
Time and leaves Singapore selectable. Save `representative.name` as
`Asia/Kuala_Lumpur`. Its `canonical_name` remains `Asia/Singapore`.

Match and rank `search_terms` in your application. They include localized
cities, names and abbreviations from all members. Los Angeles matches PT,
PST and PDT year-round, while `abbreviation` shows the requested instant's
season. PST also matches Manila. IANA paths are excluded so a search for
“Pacific” won't match every `Pacific/` location.

After matching a term, pass the original string from `search_terms` to
`Zonex.search_target/2`. It returns the matching member even when the city
has multiple equivalent IDs. For example, with Toronto saved above:

```elixir
member = Zonex.search_target(eastern, "Indianapolis") || eastern.representative
member.name # "America/Indiana/Indianapolis"
```

Pass the saved ID in `:preferred` when building the groups. If it is
`America/Indianapolis`, the same search keeps that alias. Exact regional
names select the first matching member in preference order. For example,
“Malaysia Time” selects Kuching even with Brunei saved, or Kuala Lumpur
if you prefer it. Broad terms like PT, PDT and Pacific Time return `nil`
so you can keep the representative. Unknown terms also return `nil`, so
apply the fallback only after matching. `group.search_member_ids[term]`
still lists every contributor.

If you only need the representatives, `Zonex.list_representative/2` returns
the same rows in the same order without building the other members' labels.
Both functions group by CLDR metazone and regional clock rules. The first
matching `:preferred` ID wins. Otherwise Zonex uses a regional default when
available, such as Anchorage for Alaska or Lisbon for Western Europe. It
then falls back to CLDR's reference location (the golden zone), then the
alphabetically first canonical ID. Locale affects labels and search terms only.

For recurring events, pass `:until` to separate locations whose clocks
diverge during the booking window. For example, Los Angeles and Vancouver
both observe UTC−7 in July 2026, but only Los Angeles falls back in November:

```elixir
Zonex.list_groups(~U[2026-07-01 00:00:00Z], until: ~U[2027-07-01 00:00:00Z])
```

The end must be a later `DateTime` and is exclusive. If the window extends
beyond the precomputed periods for any location, Zonex raises `ArgumentError`
with the latest supported end for the active Tzdata snapshot. Zonex checks
every offset change in the window. Regional choices such as
Arizona and northeastern British Columbia remain separate even when their
clocks agree. Without `:until`, Zonex compares offsets only at the start.

Returned names and offsets describe the start of the window. If two choices
still share a label, show `exemplar_city` alongside it to tell them apart.

### List locations by UTC offset

This example builds `{label, value}` pairs for a select input. It keeps UTC
but hides other `Etc/` zones and legacy identifiers. Sort by `offset` (seconds)
and use `formatted_offset` for display.

```elixir
instant = DateTime.utc_now()
locale = :en

zones =
  Zonex.list_locations(instant, locale: locale)
  |> Enum.sort_by(&{&1.offset, &1.generic_long_name, &1.exemplar_city})

options =
  Enum.map(zones, fn
    %{name: "Etc/UTC"} ->
      {"UTC", "Etc/UTC"}

    zone ->
      label = "(UTC#{zone.formatted_offset}) #{zone.generic_long_name}: #{zone.exemplar_city}"
      {label, zone.name}
  end)
```

### Group locations by time zone name

Use `generic_long_name` as a group heading and let the user choose a city
within it. Keep each IANA identifier selectable. Locations that share a
label or offset today can follow different rules later. For example, Denver
and Phoenix share an offset in winter but differ in summer.

```elixir
groups =
  zones
  |> Enum.group_by(& &1.generic_long_name, &{&1.exemplar_city || "UTC", &1.name})
  |> Enum.sort_by(fn {label, _cities} -> label end)
```

### Restore saved selections outside the grouped picker

For an alias outside the geographic members, such as `Canada/Pacific`, use
`Zonex.get/3` to keep the requested ID as the option value.

For a canonical-only list, resolve a saved alias without an instant or locale:

```elixir
saved_name = "Canada/Pacific"

selected =
  case Zonex.canonical_name(saved_name) do
    {:ok, name} -> name
    {:error, :zone_not_found} -> nil
  end
```

If a saved zone is valid but your filters hide it, include it as an extra
option. If the identifier is unknown, ask the user to choose a zone instead
of silently switching to UTC.

## Using the bundled IANA database

If your app already uses current Tzdata rules, no configuration change
is needed. To use the bundled snapshot offline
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
