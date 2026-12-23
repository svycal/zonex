defmodule Zonex do
  @moduledoc """
  Zonex is a library for compiling enriched time zone information.
  """

  alias Zonex.Aliases
  alias Zonex.Localization
  alias Zonex.Period
  alias Zonex.Zone
  alias Zonex.MetaZones
  alias Zonex.MetaZones.MetaZone
  alias Zonex.MetaZones.MetaZone.Variants
  alias Zonex.WindowsZones
  alias Zonex.WindowsZones.WindowsZone

  @doc """
  Lists all canonical time zones from the IANA database.

  Since names and UTC offsets vary depending on time of year
  (due to daylight saving time), you need to specify the `instant`
  at which the time zone should be expressed.

  ## Options

  * `:locale` is any locale or locale name validated
    by `Cldr.validate_locale/2`. The default is
    `Cldr.get_locale()` which returns the locale
    set for the current process
  """
  @spec list_canonical(instant :: DateTime.t(), opts :: Keyword.t()) :: [Zone.t()]
  def list_canonical(%DateTime{} = instant, opts \\ []) do
    index = Aliases.index()
    list_zones(index.canonical, instant, index.aliases, opts)
  end

  @doc """
  Lists all canonical geographic locations plus `Etc/UTC` at `instant`.

  Excludes legacy identifiers and all other `Etc/` zones. Each geographic
  location has an `exemplar_city`. UTC has no city. Accepts the same
  `:locale` option as `list_canonical/2` and preserves its ordering.
  """
  @spec list_locations(DateTime.t(), Keyword.t()) :: [Zone.t()]
  def list_locations(%DateTime{} = instant, opts \\ []) do
    index = Aliases.index()
    list_zones(location_ids(index), instant, index.aliases, opts)
  end

  @doc """
  Lists one canonical location per regional time zone at `instant`, plus UTC.

  Groups follow CLDR metazones, regional distinctions and UTC offsets. Locations
  without a metazone stand alone. The list excludes legacy identifiers and
  other `Etc/` zones and is ordered by IANA identifier.

  * `:locale` controls display names only, as in `list_canonical/2`.
  * `:preferred` lists canonical IANA identifiers in priority order. The
    first matching location in each group wins. Otherwise Zonex chooses the
    CLDR golden zone, then the alphabetically first identifier.
  """
  @spec list_representative(DateTime.t(), Keyword.t()) :: [Zone.t()]
  def list_representative(%DateTime{} = instant, opts \\ []) do
    index = Aliases.index()
    {seconds, _} = DateTime.to_gregorian_seconds(instant)
    {preferred, opts} = Keyword.pop(opts, :preferred, [])
    ranks = preferred |> Enum.uniq() |> Enum.with_index() |> Map.new()
    opts = resolve_locale(opts)

    location_ids(index)
    |> Enum.map(fn id ->
      [period] = Tzdata.periods_for_time(id, seconds, :utc)
      {group, golden} = representative_group(id, instant, period)
      rank = {Map.get(ranks, id, map_size(ranks)), not golden, id}
      {rank, {group, period.utc_off + period.std_off}, period}
    end)
    |> Enum.sort()
    |> Enum.uniq_by(&elem(&1, 1))
    |> Enum.map(fn {{_, _, id}, _, period} ->
      build_zone(id, id, instant, period, index.aliases, opts)
    end)
    |> Enum.sort_by(& &1.name)
  end

  @doc """
  Resolves an IANA identifier or alias without looking up clock rules or labels.

      iex> Zonex.canonical_name("Canada/Pacific")
      {:ok, "America/Vancouver"}

      iex> Zonex.canonical_name("Unknown/Zone")
      {:error, :zone_not_found}
  """
  @spec canonical_name(Calendar.time_zone()) ::
          {:ok, Calendar.time_zone()} | {:error, :zone_not_found}
  def canonical_name(name), do: canonical_name(name, Aliases.index())

  @doc """
  Looks up a zone by its requested IANA `name`, including aliases.

  `canonical_name` identifies the zone supplying clock rules. Display names
  use the requested location's CLDR data when available. Accepts the same
  `:locale` option as `get_canonical/3`.
  """
  @spec get(Calendar.time_zone(), DateTime.t(), Keyword.t()) ::
          {:ok, Zone.t()} | {:error, :zone_not_found}
  def get(name, %DateTime{} = instant, opts \\ []) do
    lookup(name, instant, opts, :requested)
  end

  @doc """
  Gets a zone for a given IANA time zone name.

  If the time zone is an alias (not canonical), the canonical zone
  will be returned instead. This includes legacy aliases such as
  `"CET"`, which Tzdata links to a canonical Olson name.

  Since names and UTC offsets vary depending on time of year
  (due to daylight saving time), you need to specify the `instant`
  at which the time zone should be expressed.

  ## Options

  * `:locale` is any locale or locale name validated
    by `Cldr.validate_locale/2`. The default is
    `Cldr.get_locale()` which returns the locale
    set for the current process
  """
  @spec get_canonical(zone_name :: String.t(), instant :: DateTime.t(), opts :: Keyword.t()) ::
          {:ok, Zone.t()} | {:error, :zone_not_found}
  def get_canonical(zone_name, %DateTime{} = instant, opts \\ []) do
    lookup(zone_name, instant, opts, :canonical)
  end

  @doc """
  Gets a zone for a given IANA time zone name and raises if not found.

  If the time zone is an alias (not canonical), the canonical zone
  will be returned instead. This includes legacy aliases such as `"CET"`.

  Since names and UTC offsets vary depending on time of year
  (due to daylight saving time), you need to specify the `instant`
  at which the time zone should be expressed.

  ## Options

  * `:locale` is any locale or locale name validated
    by `Cldr.validate_locale/2`. The default is
    `Cldr.get_locale()` which returns the locale
    set for the current process
  """
  @spec get_canonical!(zone_name :: String.t(), instant :: DateTime.t(), opts :: Keyword.t()) ::
          Zone.t() | no_return()
  def get_canonical!(zone_name, %DateTime{} = instant, opts \\ []) do
    case get_canonical(zone_name, instant, opts) do
      {:ok, zone} -> zone
      _ -> raise "zone not found: #{zone_name}"
    end
  end

  @doc """
  Determines if a zone name is legacy.

      iex> Zonex.legacy?("America/Chicago")
      false

      iex> Zonex.legacy?("WET")
      true
  """
  @spec legacy?(zone_name :: Calendar.time_zone()) :: boolean()
  def legacy?(zone_name) do
    # Include legacy time zones, like "EST".
    # Olson time zones (e.g. "America/Chicago") always
    # contain a /, so this is a decent enough proxy.
    !String.contains?(zone_name, "/")
  end

  @doc """
  Determines if a zone observes daylight saving time at any point
  during a calendar year (in UTC).

  Unlike the `dst` field on `Zonex.Zone`, which is whether daylight
  saving time is in effect at a given instant, this covers the whole
  year. In January, America/Denver and America/Phoenix both have
  `dst: false`, but only America/Denver observes daylight saving time.

  Returns `false` for unknown zone names.

      iex> Zonex.observes_dst?("America/Denver", 2026)
      true

      iex> Zonex.observes_dst?("America/Phoenix", 2026)
      false
  """
  @spec observes_dst?(zone_name :: Calendar.time_zone(), year :: integer()) :: boolean()
  def observes_dst?(zone_name, year) when is_integer(year) do
    year_start = :calendar.datetime_to_gregorian_seconds({{year, 1, 1}, {0, 0, 0}})
    year_end = :calendar.datetime_to_gregorian_seconds({{year + 1, 1, 1}, {0, 0, 0}})

    case Aliases.index().targets[zone_name] do
      nil -> false
      target -> dst_between?(target, year_start, year_end)
    end
  end

  # Private helpers

  defp location_ids(index) do
    Enum.filter(index.canonical, fn
      "Etc/UTC" -> true
      "Etc/" <> _ -> false
      id -> not legacy?(id)
    end)
  end

  defp list_zones(ids, instant, aliases, opts) do
    {seconds, _} = DateTime.to_gregorian_seconds(instant)
    opts = resolve_locale(opts)
    Enum.map(ids, &cast(&1, &1, instant, seconds, aliases, opts))
  end

  defp canonical_name("UTC", _), do: {:ok, "Etc/UTC"}

  defp canonical_name(name, index) do
    case index.targets[name] do
      nil -> {:error, :zone_not_found}
      target -> {:ok, target}
    end
  end

  defp lookup(name, instant, opts, mode) do
    index = Aliases.index()

    with {:ok, target} <- canonical_name(name, index) do
      {seconds, _} = DateTime.to_gregorian_seconds(instant)
      id = if mode == :canonical, do: target, else: name
      {:ok, cast(id, target, instant, seconds, index.aliases, resolve_locale(opts))}
    end
  end

  defp resolve_locale(opts) do
    backend = cldr_backend()

    case backend.validate_locale(opts[:locale] || backend.get_locale()) do
      {:ok, locale} ->
        if locale.cldr_locale_name in backend.known_locale_names() do
          Keyword.put(opts, :locale, locale)
        else
          Keyword.put(opts, :locale, backend.default_locale())
        end

      _ ->
        opts
    end
  end

  defp cast(name, target, datetime, seconds, aliases, opts) do
    [period] = Tzdata.periods_for_time(target, seconds, :utc)
    build_zone(name, target, datetime, period, aliases, opts)
  end

  defp build_zone(name, target, datetime, period, aliases, opts) do
    dst = daylight_period?(target, period)
    offset = period.utc_off + period.std_off
    formatted_offset = format_offset(offset)
    local = build_meta_zone(name, datetime, dst, opts)

    maybe_meta_zone =
      local || if(name != target, do: build_meta_zone(target, datetime, dst, opts))

    maybe_windows_zone =
      build_windows_zone(name) || if(name != target, do: build_windows_zone(target))

    long_name = build_long_name(name, maybe_meta_zone, maybe_windows_zone)
    generic_long_name = build_generic_long_name(name, maybe_meta_zone, maybe_windows_zone)

    %Zone{
      name: name,
      canonical_name: target,
      meta_zone: maybe_meta_zone,
      windows_zone: maybe_windows_zone,
      long_name: long_name,
      generic_long_name: generic_long_name,
      exemplar_city: exemplar_city(name, target, local),
      abbreviation: if(target == "Etc/GMT", do: "UTC", else: period.zone_abbr),
      aliases: Map.get(aliases, target, []),
      zone: Period.from_tzdata(period),
      offset: offset,
      formatted_offset: formatted_offset,
      golden: golden?(name, local),
      legacy: legacy?(name),
      dst: dst,
      canonical: name == target
    }
    |> apply_display_names(datetime, opts[:locale])
  end

  # Effective instants are UTC so historical lookups keep their own clock rules.
  @display_names %{
    "America/Yellowknife" => {~U[2026-11-01 08:00:00Z], "Northwest Territories Time", "NTT"},
    "America/Rainy_River" =>
      {~U[2026-11-01 07:00:00Z], "Central Time (Northwestern Ontario)", "UTC−5"},
    "America/Atikokan" => {~U[1945-09-30 07:00:00Z], "Eastern Standard Time", nil},
    "America/Coral_Harbour" => {~U[1945-09-30 06:00:00Z], "Eastern Standard Time", nil},
    "America/Cayman" => {~U[1912-02-01 05:07:10Z], "Cayman Islands Time", nil},
    "America/Creston" => {~U[1918-06-02 08:00:00Z], "Mountain Standard Time", nil},
    "America/Blanc-Sablon" => {~U[1945-09-30 05:00:00Z], "Atlantic Standard Time", nil},
    # Mountain Time
    "America/Phoenix" => {~U[1967-10-29 08:00:00Z], "Arizona Time", nil},
    "America/Dawson_Creek" => {~U[1972-08-30 09:00:00Z], "Mountain Time (Northeastern BC)", nil},
    "America/Fort_Nelson" => {~U[2015-03-08 10:00:00Z], "Mountain Time (Northeastern BC)", nil},
    # Central Time. Mexican border zones that still change clocks keep Central Time.
    "America/Regina" => {~U[1960-04-24 09:00:00Z], "Saskatchewan Time", nil},
    "America/Swift_Current" => {~U[1972-04-30 09:00:00Z], "Saskatchewan Time", nil},
    "America/Bahia_Banderas" => {~U[2022-10-30 07:00:00Z], "Central Time (Mexico)", nil},
    "America/Chihuahua" => {~U[2022-10-30 08:00:00Z], "Central Time (Mexico)", nil},
    "America/Merida" => {~U[2022-10-30 07:00:00Z], "Central Time (Mexico)", nil},
    "America/Mexico_City" => {~U[2022-10-30 07:00:00Z], "Central Time (Mexico)", nil},
    "America/Monterrey" => {~U[2022-10-30 07:00:00Z], "Central Time (Mexico)", nil},
    "America/Belize" => {~U[1983-02-12 05:00:00Z], "Central America Time", nil},
    "America/Costa_Rica" => {~U[1992-03-15 05:00:00Z], "Central America Time", nil},
    "America/El_Salvador" => {~U[1988-09-25 05:00:00Z], "Central America Time", nil},
    "America/Guatemala" => {~U[2006-10-01 05:00:00Z], "Central America Time", nil},
    "America/Managua" => {~U[2006-10-01 06:00:00Z], "Central America Time", nil},
    "America/Tegucigalpa" => {~U[2006-08-07 05:00:00Z], "Central America Time", nil},
    # Eastern and Atlantic Time
    "America/Cancun" => {~U[2015-02-01 08:00:00Z], "Eastern Time (Cancún)", nil},
    "America/Jamaica" => {~U[1983-10-30 06:00:00Z], "Jamaica Time", nil},
    "America/Panama" => {~U[1908-04-22 05:19:36Z], "Panama Time", nil},
    "America/Barbados" => {~U[1980-09-25 05:00:00Z], "Atlantic Time (Caribbean)", nil},
    "America/Martinique" => {~U[1980-09-28 03:00:00Z], "Atlantic Time (Caribbean)", nil},
    "America/Puerto_Rico" => {~U[1945-09-30 05:00:00Z], "Atlantic Time (Caribbean)", nil},
    "America/Santo_Domingo" => {~U[2000-12-03 06:00:00Z], "Atlantic Time (Caribbean)", nil},
    # Australian Eastern and Central Time
    "Australia/Brisbane" =>
      {~U[1992-02-29 16:00:00Z], "Australian Eastern Time (Queensland)", nil},
    "Australia/Lindeman" =>
      {~U[1994-03-05 16:00:00Z], "Australian Eastern Time (Queensland)", nil},
    "Australia/Darwin" =>
      {~U[1944-03-25 16:30:00Z], "Australian Central Time (Northern Territory)", nil},
    # These zones use the same offsets as Athens, but switch at different instants.
    "Africa/Cairo" => {~U[2023-04-27 22:00:00Z], "Egypt Time", nil},
    "Asia/Beirut" => {~U[1999-03-27 22:00:00Z], "Lebanon Time", nil},
    "Asia/Gaza" => {~U[2026-03-28 00:00:00Z], "Palestine Time", nil},
    "Asia/Hebron" => {~U[2026-03-28 00:00:00Z], "Palestine Time", nil},
    # Other regional labels and abbreviations
    "Africa/Algiers" => {~U[1981-05-01 00:00:00Z], "Algeria Time", :keep},
    "Antarctica/Troll" => {~U[2005-02-12 00:00:00Z], "Troll Station Time", :keep},
    "Africa/Tunis" => {~U[2008-10-26 01:00:00Z], "Tunisia Time", :keep},
    "Africa/Tripoli" => {~U[2013-10-25 00:00:00Z], "Libya Time", :keep},
    "Europe/Kaliningrad" => {~U[2014-10-25 23:00:00Z], "Kaliningrad Time", :keep},
    "America/Punta_Arenas" => {~U[2016-12-04 03:00:00Z], "Magallanes Time", "UTC−3"},
    "America/Santiago" => {~U[2016-12-04 03:00:00Z], "Chile Time", {"CLT", "CLST"}},
    "America/Coyhaique" => {~U[2025-03-20 03:00:00Z], "Aysén Time", "UTC−3"},
    "Africa/Casablanca" => {~U[2026-09-20 01:00:00Z], "Morocco Time", "GMT"},
    "Africa/El_Aaiun" => {~U[2026-09-20 01:00:00Z], "Western Sahara Time", "GMT"},
    "America/Vancouver" => {~U[2026-11-01 09:00:00Z], "Pacific Time (British Columbia)", "PCT"},
    "America/Los_Angeles" => {~U[2026-11-01 09:00:00Z], "Pacific Time (US)", nil},
    "America/Edmonton" => {~U[2026-11-01 08:00:00Z], "Alberta Time", "ABT"},
    "America/Inuvik" => {~U[2026-11-01 08:00:00Z], "Northwest Territories Time", "NTT"},
    "America/Winnipeg" => {~U[2026-11-01 07:00:00Z], "Manitoba Standard Time", "MBT"}
  }

  @fallback_cities %{"Antarctica/Palmer" => "Palmer Land", "Asia/Urumqi" => "Ürümqi"}

  # CLDR can merge regions before the application's IANA snapshot does.
  @clock_peers %{
    "Europe/Chisinau" => {~U[2022-03-27 00:00:00Z], "Europe/Athens", "Moldova Time"},
    "America/Chihuahua" => {~U[2022-10-30 08:00:00Z], "America/Mexico_City", "Chihuahua Time"},
    "America/Ojinaga" => {~U[2022-10-30 08:00:00Z], "America/Chicago", "Ojinaga Time"},
    "America/Mazatlan" => {~U[2022-10-30 08:00:00Z], "America/Hermosillo", "Mazatlán Time"},
    "Antarctica/Casey" => {~U[2023-03-08 16:00:00Z], "Australia/Perth", "Casey Time"},
    "Asia/Almaty" => {~U[2024-02-29 18:00:00Z], "Asia/Aqtobe", "East Kazakhstan Time"},
    "Asia/Qostanay" => {~U[2024-02-29 18:00:00Z], "Asia/Aqtobe", "East Kazakhstan Time"},
    "America/Scoresbysund" => {~U[2024-03-31 01:00:00Z], "America/Nuuk", "East Greenland Time"}
  }

  @fixed_offsets %{
    "PCT" => -25_200,
    "ABT" => -21_600,
    "NTT" => -21_600,
    "MBT" => -18_000,
    "UTC−5" => -18_000,
    "UTC−3" => -10_800,
    "GMT" => 0
  }

  defp representative_group("Etc/UTC", _, _), do: {:utc, false}

  defp representative_group(id, instant, period) do
    case MetaZones.resolve(MetaZones.rules_for_zone(id), instant) do
      {:ok, meta} ->
        regional = display_rule(id, instant, period.until.utc, period.utc_off + period.std_off)
        group = if regional, do: elem(regional, 0), else: meta
        {group, "001" in MetaZones.territories(id, meta)}

      {:error, :meta_zone_not_found} ->
        {id, false}
    end
  end

  defp display_rule(id, datetime, until, offset) do
    alternate_rule(id, datetime) || regional_rule(id, datetime, until, offset)
  end

  defp alternate_rule(id, datetime) do
    with {from, peer, name} <- @clock_peers[id],
         true <- DateTime.compare(datetime, from) != :lt,
         {:ok, peer} <- canonical_name(peer) do
      {seconds, _} = DateTime.to_gregorian_seconds(datetime)
      year = DateTime.from_gregorian_seconds(seconds).year
      first = :calendar.datetime_to_gregorian_seconds({{year, 1, 1}, {0, 0, 0}})
      last = :calendar.datetime_to_gregorian_seconds({{year + 1, 1, 1}, {0, 0, 0}})
      start = max(first, elem(DateTime.to_gregorian_seconds(from), 0))
      if clocks_differ?(id, peer, start, last), do: {name, :city}
    else
      _ -> nil
    end
  end

  defp clocks_differ?(_, _, :max, _), do: false
  defp clocks_differ?(_, _, start, last) when start >= last, do: false

  defp clocks_differ?(id, peer, start, last) do
    [a] = Tzdata.periods_for_time(id, start, :utc)
    [b] = Tzdata.periods_for_time(peer, start, :utc)

    a.utc_off + a.std_off != b.utc_off + b.std_off or
      clocks_differ?(id, peer, min(a.until.utc, b.until.utc), last)
  end

  defp regional_rule(id, datetime, until, offset) do
    with {from, english, abbreviation} <- @display_names[id],
         true <- DateTime.compare(datetime, from) != :lt do
      cond do
        compatible_clock?(until, offset, abbreviation) -> {english, abbreviation}
        abbreviation == "GMT" -> {english, :keep}
        true -> nil
      end
    else
      _ -> nil
    end
  end

  defp apply_display_names(zone, datetime, %{language: language} = locale) do
    id = if Map.has_key?(@display_names, zone.name), do: zone.name, else: zone.canonical_name
    zone = if language == "en", do: fallback_display_name(zone), else: localize(zone, locale)

    case display_rule(id, datetime, zone.zone.until, zone.offset) do
      nil ->
        zone

      {english, :city} when language == "en" ->
        apply_regional_name(zone, english, :keep)

      {_, :city} ->
        formats = Localization.formats(cldr_backend(), locale.cldr_locale_name)
        Localization.fallback(zone, zone.exemplar_city || default_city(id), formats)

      {english, abbreviation} ->
        name = if language == "en", do: english, else: localized_name(zone, id, locale)
        apply_regional_name(zone, name, abbreviation)
    end
  end

  defp apply_display_names(zone, _, _), do: zone

  defp apply_regional_name(zone, name, abbreviation) do
    zone = %{zone | generic_long_name: name}

    case abbreviation do
      nil -> zone
      :keep -> %{zone | long_name: name}
      {standard, daylight} -> %{zone | abbreviation: if(zone.dst, do: daylight, else: standard)}
      fixed -> %{zone | long_name: name, abbreviation: fixed}
    end
  end

  # A seasonal clock can match the fixed offset for only part of the year.
  defp compatible_clock?(until, offset, abbreviation) when is_binary(abbreviation) do
    until == :max and offset == Map.fetch!(@fixed_offsets, abbreviation)
  end

  defp compatible_clock?(_, _, _), do: true

  defp localize(%{meta_zone: nil, legacy: false} = zone, locale) do
    city =
      case name_info(Aliases.cldr_name(zone.name), "GMT", locale: locale) do
        {:ok, info} -> info.exemplar_city || default_city(zone.name)
        _ -> default_city(zone.name)
      end

    Localization.fallback(
      zone,
      city,
      Localization.formats(cldr_backend(), locale.cldr_locale_name)
    )
  end

  defp localize(%{meta_zone: %{name: name, long: %{generic: nil}}} = zone, locale)
       when name in ["British", "Irish"] do
    %{zone | generic_long_name: localized_name(zone, zone.canonical_name, locale)}
  end

  defp localize(zone, _), do: zone

  defp localized_name(%{meta_zone: nil} = zone, _, _), do: zone.generic_long_name
  defp localized_name(zone, "America/Santiago", _), do: zone.generic_long_name

  defp localized_name(zone, id, locale) do
    formats = Localization.formats(cldr_backend(), locale.cldr_locale_name)
    Localization.qualify(zone, id, locale, formats)
  end

  defp fallback_display_name(%{canonical: true, meta_zone: nil, name: id} = zone)
       when not is_map_key(@fallback_cities, id) do
    if MetaZones.rules_for_zone(id) == [], do: city_label(zone), else: zone
  end

  defp fallback_display_name(zone), do: city_label(zone)

  defp city_label(%{name: id, long_name: id, generic_long_name: id} = zone)
       when is_binary(zone.exemplar_city) do
    name = zone.exemplar_city <> " Time"
    %{zone | generic_long_name: name, long_name: name}
  end

  defp city_label(%{name: id, long_name: id, exemplar_city: city} = zone)
       when is_binary(city) do
    %{zone | long_name: city <> " Time"}
  end

  defp city_label(zone), do: zone

  defp build_generic_long_name(_, %{long: %{generic: name}}, _)
       when is_binary(name),
       do: name

  defp build_generic_long_name(_, %{long: %{standard: name}}, _)
       when is_binary(name),
       do: name

  defp build_generic_long_name(_, _, %{name: name}) when is_binary(name), do: name
  defp build_generic_long_name(name, _, _), do: name

  defp build_long_name(_, %{long: %{current: name}}, _)
       when is_binary(name),
       do: name

  defp build_long_name(_, %{long: %{generic: name}}, _)
       when is_binary(name),
       do: name

  defp build_long_name(_, _, %{name: name}) when is_binary(name), do: name
  defp build_long_name(name, _, _), do: name

  # CLDR shares a metazone lookup ID across these distinct locations.
  @distinct_cities ~w(America/Coral_Harbour America/Fort_Wayne America/Rosario
                      Australia/Canberra Australia/Currie Europe/Uzhgorod Europe/Zaporozhye Pacific/Yap)
  defp exemplar_city("America/Argentina/ComodRivadavia", _, _), do: "Comodoro Rivadavia"

  defp exemplar_city(name, _, _) when name in @distinct_cities do
    default_city(name)
  end

  defp exemplar_city(_, _, %{exemplar_city: city}), do: city

  defp exemplar_city(name, name, nil), do: @fallback_cities[name] || default_city(name)

  defp exemplar_city(name, _, nil) do
    case String.split(name, "/", parts: 2) do
      [area, _]
      when area in ~w(Africa America Antarctica Arctic Asia Atlantic Europe Indian Pacific) ->
        default_city(name)

      _ ->
        nil
    end
  end

  # CLDR omits city names that can be derived from the last part of the ID.
  defp default_city("Etc/" <> _), do: nil

  defp default_city(name) do
    if not legacy?(name), do: name |> Path.basename() |> String.replace("_", " ")
  end

  # Tzdata uses negative DST for a few zones (e.g. Europe/Dublin), where
  # winter is a DST period with a negative offset and summer is standard
  # time. CLDR follows the rearguard tz format, which flips these so that
  # summer is daylight time. So a standard period followed by a negative
  # DST period with the same base offset counts as daylight time.
  defp daylight_period?(_zone_name, %{std_off: std_off}) when std_off > 0, do: true
  defp daylight_period?(_zone_name, %{std_off: std_off}) when std_off < 0, do: false

  defp daylight_period?(zone_name, %{std_off: 0, utc_off: utc_off, until: %{utc: until}})
       when is_integer(until) do
    case Tzdata.periods_for_time(zone_name, until, :utc) do
      [%{std_off: std_off, utc_off: ^utc_off} | _] -> std_off < 0
      _ -> false
    end
  end

  defp daylight_period?(_zone_name, _period), do: false

  defp dst_between?(_zone_name, from, until) when from >= until, do: false

  # Any non-zero DST offset means the clocks shift during the year, whether
  # Tzdata expresses the shift as positive or negative DST.
  defp dst_between?(zone_name, from, until) do
    case Tzdata.periods_for_time(zone_name, from, :utc) do
      [period | _] ->
        cond do
          period.std_off != 0 -> true
          is_integer(period.until.utc) -> dst_between?(zone_name, period.until.utc, until)
          true -> false
        end

      _ ->
        false
    end
  end

  defp build_windows_zone(zone_name) do
    if name = WindowsZones.standard_name(zone_name) do
      %WindowsZone{name: name}
    else
      nil
    end
  end

  defp build_meta_zone(zone_name, datetime, dst, opts) do
    rules = MetaZones.rules_for_zone(zone_name)

    with {:ok, mzone} <- MetaZones.resolve(rules, datetime),
         {:ok, info} <- name_info(Aliases.cldr_name(zone_name), mzone, opts) do
      %MetaZone{
        name: mzone,
        territories: MetaZones.territories(zone_name, mzone),
        long: build_name_variants(info.long, dst),
        short: build_name_variants(info.short, dst),
        exemplar_city: info.exemplar_city || default_city(zone_name)
      }
    else
      _ -> nil
    end
  end

  defp build_name_variants(%_{} = data, dst) do
    %Variants{
      generic: data.generic,
      standard: data.standard,
      daylight: data.daylight,
      current: current_name(data, dst)
    }
  end

  defp build_name_variants(_, _), do: nil

  defp name_info("Antarctica/DumontDUrville", "DumontDUrville", opts) do
    tz_name_backend().resolve("Antarctica/Dumont_D_Urville", "dumont_d_urville", opts)
  end

  defp name_info(zone_name, mzone, opts) do
    case tz_name_backend().resolve(zone_name, String.downcase(mzone), opts) do
      {:error, _} when mzone in ["British", "Irish"] ->
        fallback = tz_name_backend().resolve(zone_name, "gmt", opts)

        case {fallback, opts[:locale]} do
          {{:ok, info}, %{language: "en"}} -> {:ok, put_in(info.long.generic, "#{mzone} Time")}
          _ -> fallback
        end

      result ->
        result
    end
  end

  defp current_name(%{daylight: daylight}, true) when is_binary(daylight), do: daylight
  defp current_name(%{standard: standard}, false) when is_binary(standard), do: standard
  defp current_name(%{generic: generic}, _), do: generic

  defp golden?(_, %{territories: territories}), do: "001" in territories
  defp golden?(_, _), do: false

  # Logic borrowed from Timex inspect logic:
  # https://github.com/bitwalker/timex/blob/45424fa293066b210eaf94dd650707343583d085/lib/timezone/inspect.ex#L6
  defp format_offset(total_offset) do
    offset_hours = div(total_offset, 60 * 60)
    offset_mins = div(rem(total_offset, 60 * 60), 60)
    hour = "#{pad_numeric(offset_hours)}"
    min = "#{pad_numeric(abs(offset_mins))}"

    if offset_hours + offset_mins >= 0 do
      "+#{hour}:#{min}"
    else
      "#{hour}:#{min}"
    end
  end

  defp pad_numeric(number) when is_integer(number), do: pad_numeric("#{number}")

  defp pad_numeric(<<?-, number_str::binary>>) do
    res = pad_numeric(number_str)
    <<?-, res::binary>>
  end

  defp pad_numeric(number_str) do
    min_width = 2
    len = String.length(number_str)

    if len < min_width do
      String.duplicate("0", min_width - len) <> number_str
    else
      number_str
    end
  end

  defp cldr_backend do
    Application.fetch_env!(:zonex, :cldr_backend)
  end

  defp tz_name_backend do
    Module.concat(cldr_backend(), TimeZoneName)
  end
end
