defmodule Zonex do
  @moduledoc """
  Zonex is a library for compiling enriched time zone information.
  """

  alias Zonex.Aliases
  alias Zonex.DisplayNames
  alias Zonex.ExemplarCities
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
  Lists one location per regional time zone at `instant`, plus UTC.

  Groups follow CLDR metazones, regional distinctions and UTC offsets. Locations
  without a metazone stand alone. The list excludes legacy identifiers and
  other `Etc/` zones and is ordered by IANA identifier.

  * `:locale` controls display names only, as in `list_canonical/2`.
  * `:until` is an exclusive `DateTime` later than `instant`. An invalid end
    or one beyond Tzdata's precomputed coverage raises `ArgumentError`. When supplied,
    locations in a group must have the same total UTC offset throughout
    the window, including every transition. Returned zones still describe
    `instant`. Without `:until`, only the offset at `instant` is compared.
  * `:preferred` lists IANA locations in priority order, including geographic
    aliases. The first match in each group wins. Otherwise Zonex chooses
    its regional default, then the CLDR golden zone, then the alphabetically
    first canonical identifier.
  """
  @spec list_representative(DateTime.t(), Keyword.t()) :: [Zone.t()]
  def list_representative(%DateTime{} = instant, opts \\ []) do
    map_groups(instant, opts, fn [first | _], build -> build.(first) end)
  end

  @type group :: %{
          representative: Zone.t(),
          members: [Zone.t(), ...],
          search_terms: [String.t()]
        }

  @doc """
  Lists the groups behind `list_representative/2` with the same options and order.

  `:members` starts with the representative and includes geographic aliases
  under their canonical clock. Each member retains its own `name` and labels
  as in `get/3`. Pass a saved ID first in `:preferred` to display it in place.

  `:search_terms` contains distinct localized cities, display names and current
  abbreviations across members, without IANA paths. Callers handle matching
  and ranking.
  """
  @spec list_groups(DateTime.t(), Keyword.t()) :: [group()]
  def list_groups(%DateTime{} = instant, opts \\ []) do
    map_groups(instant, opts, fn candidates, build ->
      members = Enum.map(candidates, build)
      %{representative: hd(members), members: members, search_terms: search_terms(members)}
    end)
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
      exemplar_city: ExemplarCities.resolve(name, target, local),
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

  defp window_end(_, :error, _), do: nil

  defp window_end(instant, {:ok, finish}, ids) do
    unless is_struct(finish, DateTime) and DateTime.compare(finish, instant) == :gt do
      raise ArgumentError, ":until must be a DateTime later than the start instant"
    end

    limit = schedule_limit(ids)

    if DateTime.compare(finish, limit) == :gt do
      raise ArgumentError,
            ":until must be at or before #{DateTime.to_iso8601(limit)}, the end of Tzdata's precomputed coverage"
    end

    # Tzdata transitions fall on whole seconds. Include one at the last
    # second only when the exclusive end extends into that second.
    {seconds, microseconds} = DateTime.to_gregorian_seconds(finish)
    if microseconds == 0, do: seconds, else: seconds + 1
  end

  # Tzdata's far-future generator cannot model every zone's rules. Only
  # compare windows covered by stored periods for every candidate location.
  defp schedule_limit(ids) do
    version = Tzdata.tzdata_version()
    key = {__MODULE__, :schedule_limit}

    case :persistent_term.get(key, nil) do
      {^version, limit} ->
        limit

      _ ->
        ends =
          for id <- ids, {:ok, periods} = Tzdata.periods(id), do: List.last(periods).until.utc

        limit = ends |> Enum.min() |> DateTime.from_gregorian_seconds()
        :persistent_term.put(key, {version, limit})
        limit
    end
  end

  defp map_groups(instant, opts, render) do
    index = Aliases.index()
    ids = location_ids(index)
    finish = window_end(instant, Keyword.fetch(opts, :until), ids)
    {seconds, _} = DateTime.to_gregorian_seconds(instant)
    {preferred, opts} = Keyword.pop(opts, :preferred, [])
    ranks = preferred |> Enum.uniq() |> Enum.with_index() |> Map.new()
    opts = resolve_locale(opts)

    build = fn {name, target, period, _} ->
      build_zone(name, target, instant, period, index.aliases, opts)
    end

    ids
    |> Enum.map(fn id ->
      [period] = Tzdata.periods_for_time(id, seconds, :utc)
      {group, priority} = representative_group(id, instant, period)
      {{group, period.utc_off + period.std_off}, {id, period, priority}}
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.flat_map(fn {{_, offset}, clocks} -> split_clocks(clocks, offset, finish) end)
    |> Enum.map(&rank_members(&1, index.aliases, ranks))
    |> Enum.sort_by(fn [{name, _, _, _} | _] -> name end)
    |> Enum.map(&render.(&1, build))
  end

  defp split_clocks(clocks, _, nil), do: [clocks]
  defp split_clocks([_] = clocks, _, _), do: [clocks]

  defp split_clocks(clocks, offset, finish) do
    clocks
    |> Enum.group_by(fn {id, period, _} ->
      offset_changes(id, period.until.utc, offset, finish)
    end)
    |> Map.values()
  end

  defp rank_members(clocks, aliases, ranks) do
    clocks
    |> Enum.flat_map(fn {id, period, priority} ->
      places = Enum.filter(Map.get(aliases, id, []), &ExemplarCities.geographic_alias?/1)
      Enum.map([id | places], &{&1, id, period, priority})
    end)
    |> Enum.sort_by(fn {name, id, _, priority} ->
      {Map.get(ranks, name, map_size(ranks)), name != id, priority, name}
    end)
  end

  defp search_terms(members) do
    members
    |> Enum.flat_map(fn zone ->
      # A regional override can supersede the metazone's seasonal abbreviation.
      short =
        case zone.meta_zone do
          %{long: %{current: name}, short: %{current: abbr}} when name == zone.long_name -> abbr
          _ -> nil
        end

      [zone.exemplar_city, zone.generic_long_name, zone.long_name, zone.abbreviation, short]
    end)
    |> Enum.reject(&(is_nil(&1) or String.contains?(&1, "/")))
    |> Enum.uniq()
  end

  defp offset_changes(_, at, _, finish) when at == :max or at >= finish, do: []

  defp offset_changes(id, at, previous, finish) do
    [period] = Tzdata.periods_for_time(id, at, :utc)
    offset = period.utc_off + period.std_off
    rest = offset_changes(id, period.until.utc, offset, finish)
    if offset == previous, do: rest, else: [{at, offset} | rest]
  end

  # Regional splits often leave the CLDR golden zone in another group.
  # Use the metazone only when the location has no regional split.
  @representatives %{
    :caribbean => "America/Puerto_Rico",
    :central_america => "America/Guatemala",
    :central_mexico => "America/Mexico_City",
    :northeastern_bc => "America/Dawson_Creek",
    :palestine => "Asia/Gaza",
    :queensland => "Australia/Brisbane",
    :saskatchewan => "America/Regina",
    "GMT" => "Africa/Abidjan",
    # Prefer familiar cities over CLDR's Juneau, Bucharest and Canary Islands.
    "Alaska" => "America/Anchorage",
    "Europe_Eastern" => "Europe/Athens",
    "Europe_Western" => "Europe/Lisbon"
  }

  defp representative_group("Etc/UTC", _, _), do: {:utc, 0}

  defp representative_group(id, instant, period) do
    case MetaZones.resolve(MetaZones.rules_for_zone(id), instant) do
      {:ok, meta} ->
        rule =
          DisplayNames.resolve(id, instant, period.until.utc, period.utc_off + period.std_off)

        priority =
          cond do
            @representatives[rule[:group] || meta] == id -> 0
            "001" in MetaZones.territories(id, meta) -> 1
            true -> 2
          end

        {{meta, rule[:group]}, priority}

      {:error, :meta_zone_not_found} ->
        {id, 0}
    end
  end

  defp apply_display_names(zone, datetime, %{language: language} = locale) do
    id = DisplayNames.rule_id(zone)

    zone =
      if language == "en",
        do: ExemplarCities.fallback_display_name(zone),
        else: localize(zone, locale)

    case DisplayNames.resolve(id, datetime, zone.zone.until, zone.offset) do
      nil ->
        zone

      rule when language == "en" ->
        DisplayNames.apply_rule(zone, rule, rule.name)

      %{english_only: true} ->
        zone

      %{policy: :city} ->
        formats = Localization.formats(cldr_backend(), locale.cldr_locale_name)
        Localization.fallback(zone, zone.exemplar_city || ExemplarCities.default(id), formats)

      rule ->
        DisplayNames.apply_rule(zone, rule, localized_name(zone, id, locale))
    end
  end

  defp apply_display_names(zone, _, _), do: zone

  defp localize(%{meta_zone: nil, legacy: false} = zone, locale) do
    city =
      case name_info(Aliases.cldr_name(zone.name), "GMT", locale: locale) do
        {:ok, info} -> info.exemplar_city || ExemplarCities.default(zone.name)
        _ -> ExemplarCities.default(zone.name)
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
        exemplar_city: info.exemplar_city || ExemplarCities.default(zone_name)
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
