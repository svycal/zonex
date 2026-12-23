# Zonex [![Hex Docs](https://img.shields.io/hexpm/v/zonex)](https://hexdocs.pm/zonex/readme.html)

An Elixir library for compiling enriched time zone information.

## Installation

Add `zonex` to your list of dependencies in `mix.exs`. You will also need to install and configure the `ex_cldr` library with the `ex_cldr_time_zone_names` plugin, since Zonex requires a CLDR backend for compiling time zone names.

```elixir
def deps do
  [
    {:zonex, "~> 0.10.0"},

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

Use `Zonex.list_representative/2` for a compact list. Changing the locale
translates the labels without changing the selected IANA identifiers.

```elixir
Zonex.list_representative(DateTime.utc_now(),
  locale: :en,
  preferred: ["America/Mexico_City", "America/Puerto_Rico"]
)
|> Enum.sort_by(&{&1.offset, &1.name})
|> Enum.map(&{"(UTC#{&1.formatted_offset}) #{&1.generic_long_name}", &1.name})
```

Zonex groups locations by CLDR metazone and regional clock rules. The first
matching canonical ID in `:preferred` wins within each group. Otherwise,
Zonex uses CLDR's reference location (the golden zone) or the alphabetically
first ID. Keep a saved location selectable even if another city represents
its group.

For recurring events, pass `:until` to separate locations whose clocks
diverge during the booking window. For example, Los Angeles and Vancouver
both observe UTC−7 in July 2026, but only Los Angeles falls back in November:

```elixir
Zonex.list_representative(~U[2026-07-01 00:00:00Z], until: ~U[2027-07-01 00:00:00Z])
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

### Find aliases and restore saved selections

For search, match `name`, `exemplar_city`, `generic_long_name` and `aliases`.
Replace underscores with spaces when matching so “New York” finds
`America/New_York`. To offer an alias as a location in its own right, use
`Zonex.get/3` and keep the returned `name` as the option value.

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
