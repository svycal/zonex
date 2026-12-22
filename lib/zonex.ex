defmodule Zonex do
  @moduledoc """
  Zonex is a library for compiling enriched time zone information.
  """

  alias Zonex.Aliases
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
    aliases = Aliases.forward_mapping()
    opts = resolve_locale(opts)

    Tzdata.canonical_zone_list()
    |> Enum.map(&cast(&1, instant, aliases, opts))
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
  def get_canonical(zone_name, instant, opts \\ [])

  def get_canonical("UTC", %DateTime{} = instant, opts) do
    get_canonical("Etc/UTC", instant, opts)
  end

  def get_canonical(zone_name, %DateTime{} = instant, opts) do
    cond do
      Tzdata.canonical_zone?(zone_name) ->
        {:ok, cast(zone_name, instant, Aliases.forward_mapping(), resolve_locale(opts))}

      mapped_name = Tzdata.links()[zone_name] ->
        get_canonical(mapped_name, instant, opts)

      true ->
        {:error, :zone_not_found}
    end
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

    # Tzdata raises for unknown zones in far-future years, so check that
    # the zone exists first. Then walk the periods that overlap the year,
    # and check whether any of them is daylight saving time.
    Tzdata.zone_exists?(zone_name) && dst_between?(zone_name, year_start, year_end)
  end

  # Private helpers

  defp resolve_locale(opts) do
    case cldr_backend().validate_locale(opts[:locale] || cldr_backend().get_locale()) do
      {:ok, locale} -> Keyword.put(opts, :locale, locale)
      _ -> opts
    end
  end

  defp cast(name, datetime, aliases, opts) do
    zone = Timex.Timezone.get(name, datetime)
    offset = Timex.Timezone.total_offset(zone)
    formatted_offset = format_offset(offset)
    dst = dst?(name, datetime)
    maybe_meta_zone = build_meta_zone(name, datetime, dst, opts)
    maybe_windows_zone = build_windows_zone(name)
    long_name = build_long_name(name, maybe_meta_zone, maybe_windows_zone)
    generic_long_name = build_generic_long_name(name, maybe_meta_zone, maybe_windows_zone)

    %Zone{
      name: name,
      meta_zone: maybe_meta_zone,
      windows_zone: maybe_windows_zone,
      long_name: long_name,
      generic_long_name: generic_long_name,
      exemplar_city: exemplar_city(maybe_meta_zone),
      abbreviation: zone.abbreviation,
      aliases: Map.get(aliases, name, []),
      zone: zone,
      offset: offset,
      formatted_offset: formatted_offset,
      golden: golden?(name, maybe_meta_zone),
      legacy: legacy?(name),
      dst: dst,
      canonical: true
    }
    |> apply_display_names(datetime, opts[:locale])
  end

  # Use the start of each region's current clock rules in UTC. The English
  # labels distinguish zones that CLDR groups despite different schedules.
  @display_names %{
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

  # Palmer has no current metazone. Ürümqi's name first appears in CLDR 49.
  @fallback_cities %{"Antarctica/Palmer" => "Palmer Land", "Asia/Urumqi" => "Ürümqi"}

  defp apply_display_names(zone, datetime, %{language: "en"}) do
    with {from, name, abbreviation} <- @display_names[zone.name],
         true <- DateTime.compare(datetime, from) != :lt do
      zone = %{zone | generic_long_name: name}

      case abbreviation do
        nil -> zone
        :keep -> %{zone | long_name: name}
        {standard, daylight} -> %{zone | abbreviation: if(zone.dst, do: daylight, else: standard)}
        fixed -> %{zone | long_name: name, abbreviation: fixed}
      end
    else
      _ -> fallback_display_name(zone)
    end
  end

  defp apply_display_names(zone, _, _), do: zone

  defp fallback_display_name(%{name: id, long_name: id, exemplar_city: city} = zone)
       when is_binary(city) do
    %{zone | long_name: city <> " Time"}
  end

  defp fallback_display_name(%{name: id, long_name: id} = zone)
       when is_map_key(@fallback_cities, id) do
    city = @fallback_cities[id]
    name = city <> " Time"
    %{zone | generic_long_name: name, long_name: name, exemplar_city: city}
  end

  defp fallback_display_name(zone), do: zone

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

  defp exemplar_city(%{exemplar_city: city}), do: city
  defp exemplar_city(_), do: nil

  # CLDR omits city names that can be derived from the last part of the ID.
  defp default_city("Etc/" <> _), do: nil

  defp default_city(name) do
    if not legacy?(name), do: name |> Path.basename() |> String.replace("_", " ")
  end

  defp dst?(zone_name, datetime) do
    time_point = elem(DateTime.to_gregorian_seconds(datetime), 0)

    case Tzdata.periods_for_time(zone_name, time_point, :utc) do
      [period | _] -> daylight_period?(zone_name, period)
      _ -> false
    end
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

  defp name_info(zone_name, mzone, opts) do
    case tz_name_backend().resolve(zone_name, String.downcase(mzone), opts) do
      # Before CLDR 49 these used GMT with zone-specific summer names.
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
