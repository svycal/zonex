defmodule Zonex.DisplayNames do
  @moduledoc false

  # Effective instants are UTC so historical lookups keep their own clock rules.
  # Only an explicit group splits a metazone. A label alone never changes membership.
  @display_names %{
    "America/Yellowknife" => %{
      group: :northwest_territories,
      from: ~U[2026-11-01 08:00:00Z],
      name: "Northwest Territories Time",
      policy: :fixed,
      abbreviation: "NTT",
      fixed_offset: -21_600
    },
    "America/Rainy_River" => %{
      group: :northwestern_ontario,
      from: ~U[2026-11-01 07:00:00Z],
      name: "Central Time (Northwestern Ontario)",
      policy: :fixed,
      abbreviation: "UTC−5",
      fixed_offset: -18_000
    },
    "America/Atikokan" => %{
      group: :eastern_standard,
      from: ~U[1945-09-30 07:00:00Z],
      name: "Eastern Standard Time",
      policy: :generic_only
    },
    "America/Coral_Harbour" => %{
      group: :eastern_standard,
      from: ~U[1945-09-30 06:00:00Z],
      name: "Eastern Standard Time",
      policy: :generic_only
    },
    "America/Cayman" => %{
      group: :cayman,
      from: ~U[1912-02-01 05:07:10Z],
      name: "Cayman Islands Time",
      policy: :generic_only
    },
    "America/Creston" => %{
      group: :mountain_standard,
      from: ~U[1918-06-02 08:00:00Z],
      name: "Mountain Standard Time",
      policy: :generic_only
    },
    "America/Blanc-Sablon" => %{
      group: :atlantic_standard,
      from: ~U[1945-09-30 05:00:00Z],
      name: "Atlantic Standard Time",
      policy: :generic_only
    },
    # Mountain Time
    "America/Phoenix" => %{
      group: :arizona,
      from: ~U[1967-10-29 08:00:00Z],
      name: "Arizona Time",
      policy: :generic_only
    },
    "America/Dawson_Creek" => %{
      group: :northeastern_bc,
      from: ~U[1972-08-30 09:00:00Z],
      name: "Mountain Time (Northeastern BC)",
      policy: :generic_only
    },
    "America/Fort_Nelson" => %{
      group: :northeastern_bc,
      from: ~U[2015-03-08 10:00:00Z],
      name: "Mountain Time (Northeastern BC)",
      policy: :generic_only
    },
    # Central Time. Mexican border zones that still change clocks keep Central Time.
    "America/Regina" => %{
      group: :saskatchewan,
      from: ~U[1960-04-24 09:00:00Z],
      name: "Saskatchewan Time",
      policy: :generic_only
    },
    "America/Swift_Current" => %{
      group: :saskatchewan,
      from: ~U[1972-04-30 09:00:00Z],
      name: "Saskatchewan Time",
      policy: :generic_only
    },
    "America/Bahia_Banderas" => %{
      group: :central_mexico,
      from: ~U[2022-10-30 07:00:00Z],
      name: "Central Time (Mexico)",
      policy: :generic_only
    },
    "America/Chihuahua" => %{
      group: :central_mexico,
      from: ~U[2022-10-30 08:00:00Z],
      name: "Central Time (Mexico)",
      policy: :generic_only
    },
    "America/Merida" => %{
      group: :central_mexico,
      from: ~U[2022-10-30 07:00:00Z],
      name: "Central Time (Mexico)",
      policy: :generic_only
    },
    "America/Mexico_City" => %{
      group: :central_mexico,
      from: ~U[2022-10-30 07:00:00Z],
      name: "Central Time (Mexico)",
      policy: :generic_only
    },
    "America/Monterrey" => %{
      group: :central_mexico,
      from: ~U[2022-10-30 07:00:00Z],
      name: "Central Time (Mexico)",
      policy: :generic_only
    },
    "America/Belize" => %{
      group: :central_america,
      from: ~U[1983-02-12 05:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    "America/Costa_Rica" => %{
      group: :central_america,
      from: ~U[1992-03-15 05:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    "America/El_Salvador" => %{
      group: :central_america,
      from: ~U[1988-09-25 05:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    "America/Guatemala" => %{
      group: :central_america,
      from: ~U[2006-10-01 05:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    "America/Managua" => %{
      group: :central_america,
      from: ~U[2006-10-01 06:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    "America/Tegucigalpa" => %{
      group: :central_america,
      from: ~U[2006-08-07 05:00:00Z],
      name: "Central America Time",
      policy: :generic_only
    },
    # Eastern and Atlantic Time
    "America/Cancun" => %{
      group: :cancun,
      from: ~U[2015-02-01 08:00:00Z],
      name: "Eastern Time (Cancún)",
      policy: :generic_only
    },
    "America/Jamaica" => %{
      group: :jamaica,
      from: ~U[1983-10-30 06:00:00Z],
      name: "Jamaica Time",
      policy: :generic_only
    },
    "America/Panama" => %{
      group: :panama,
      from: ~U[1908-04-22 05:19:36Z],
      name: "Panama Time",
      policy: :generic_only
    },
    "America/Barbados" => %{
      group: :caribbean,
      from: ~U[1980-09-25 05:00:00Z],
      name: "Atlantic Time (Caribbean)",
      policy: :generic_only
    },
    "America/Martinique" => %{
      group: :caribbean,
      from: ~U[1980-09-28 03:00:00Z],
      name: "Atlantic Time (Caribbean)",
      policy: :generic_only
    },
    "America/Puerto_Rico" => %{
      group: :caribbean,
      from: ~U[1945-09-30 05:00:00Z],
      name: "Atlantic Time (Caribbean)",
      policy: :generic_only
    },
    "America/Santo_Domingo" => %{
      group: :caribbean,
      from: ~U[2000-12-03 06:00:00Z],
      name: "Atlantic Time (Caribbean)",
      policy: :generic_only
    },
    # Australian Eastern and Central Time
    "Australia/Brisbane" => %{
      group: :queensland,
      from: ~U[1992-02-29 16:00:00Z],
      name: "Australian Eastern Time (Queensland)",
      policy: :generic_only
    },
    "Australia/Lindeman" => %{
      group: :queensland,
      from: ~U[1994-03-05 16:00:00Z],
      name: "Australian Eastern Time (Queensland)",
      policy: :generic_only
    },
    "Australia/Darwin" => %{
      group: :northern_territory,
      from: ~U[1944-03-25 16:30:00Z],
      name: "Australian Central Time (Northern Territory)",
      policy: :generic_only
    },
    # These zones use the same offsets as Athens, but switch at different instants.
    "Africa/Cairo" => %{
      group: :egypt,
      from: ~U[2023-04-27 22:00:00Z],
      name: "Egypt Time",
      policy: :generic_only
    },
    "Asia/Beirut" => %{
      group: :lebanon,
      from: ~U[1999-03-27 22:00:00Z],
      name: "Lebanon Time",
      policy: :generic_only
    },
    "Asia/Gaza" => %{
      group: :palestine,
      from: ~U[2026-03-28 00:00:00Z],
      name: "Palestine Time",
      policy: :generic_only
    },
    "Asia/Hebron" => %{
      group: :palestine,
      from: ~U[2026-03-28 00:00:00Z],
      name: "Palestine Time",
      policy: :generic_only
    },
    # Other regional labels and abbreviations
    "Pacific/Honolulu" => %{
      from: ~U[1947-06-08 12:30:00Z],
      name: "Hawaii Time",
      policy: :generic_only,
      english_only: true
    },
    "America/Adak" => %{
      from: ~U[1983-10-30 12:00:00Z],
      name: "Aleutian Time",
      policy: :generic_only,
      english_only: true
    },
    "Australia/Eucla" => %{
      from: ~U[2009-03-28 17:15:00Z],
      name: "Australian Central Western Time",
      policy: :generic_only,
      english_only: true
    },
    "Pacific/Apia" => %{
      from: ~U[2021-04-03 14:00:00Z],
      name: "Samoa Time (Apia)",
      policy: :generic_only,
      english_only: true
    },
    "Africa/Algiers" => %{
      group: :algeria,
      from: ~U[1981-05-01 00:00:00Z],
      name: "Algeria Time",
      policy: :both_names
    },
    "Antarctica/Troll" => %{
      group: :troll,
      from: ~U[2005-02-12 00:00:00Z],
      name: "Troll Station Time",
      policy: :both_names
    },
    "Africa/Tunis" => %{
      group: :tunisia,
      from: ~U[2008-10-26 01:00:00Z],
      name: "Tunisia Time",
      policy: :both_names
    },
    "Africa/Tripoli" => %{
      group: :libya,
      from: ~U[2013-10-25 00:00:00Z],
      name: "Libya Time",
      policy: :both_names
    },
    "Europe/Kaliningrad" => %{
      group: :kaliningrad,
      from: ~U[2014-10-25 23:00:00Z],
      name: "Kaliningrad Time",
      policy: :both_names
    },
    "America/Punta_Arenas" => %{
      group: :magallanes,
      from: ~U[2016-12-04 03:00:00Z],
      name: "Magallanes Time",
      policy: :fixed,
      abbreviation: "UTC−3",
      fixed_offset: -10_800
    },
    "America/Santiago" => %{
      group: :chile,
      from: ~U[2016-12-04 03:00:00Z],
      name: "Chile Time",
      policy: :seasonal,
      standard: "CLT",
      daylight: "CLST"
    },
    "America/Coyhaique" => %{
      group: :aysen,
      from: ~U[2025-03-20 03:00:00Z],
      name: "Aysén Time",
      policy: :fixed,
      abbreviation: "UTC−3",
      fixed_offset: -10_800
    },
    "Africa/Casablanca" => %{
      group: :morocco,
      from: ~U[2026-09-20 01:00:00Z],
      name: "Morocco Time",
      policy: :fixed,
      abbreviation: "GMT",
      fixed_offset: 0,
      fallback: :both_names
    },
    "Africa/El_Aaiun" => %{
      group: :western_sahara,
      from: ~U[2026-09-20 01:00:00Z],
      name: "Western Sahara Time",
      policy: :fixed,
      abbreviation: "GMT",
      fixed_offset: 0,
      fallback: :both_names
    },
    "America/Vancouver" => %{
      group: :british_columbia,
      from: ~U[2026-11-01 09:00:00Z],
      name: "Pacific Time (British Columbia)",
      policy: :fixed,
      abbreviation: "PCT",
      fixed_offset: -25_200
    },
    "America/Los_Angeles" => %{
      from: ~U[2026-11-01 09:00:00Z],
      name: "Pacific Time (US)",
      policy: :generic_only
    },
    "America/Edmonton" => %{
      group: :alberta,
      from: ~U[2026-11-01 08:00:00Z],
      name: "Alberta Time",
      policy: :fixed,
      abbreviation: "ABT",
      fixed_offset: -21_600
    },
    "America/Inuvik" => %{
      group: :northwest_territories,
      from: ~U[2026-11-01 08:00:00Z],
      name: "Northwest Territories Time",
      policy: :fixed,
      abbreviation: "NTT",
      fixed_offset: -21_600
    },
    "America/Winnipeg" => %{
      group: :manitoba,
      from: ~U[2026-11-01 07:00:00Z],
      name: "Manitoba Time",
      policy: :fixed,
      abbreviation: "MBT",
      fixed_offset: -18_000
    }
  }

  # CLDR can merge regions before the application's IANA snapshot does.
  @clock_peers %{
    "Europe/Chisinau" => %{
      group: :moldova,
      from: ~U[2022-03-27 00:00:00Z],
      peer: "Europe/Athens",
      name: "Moldova Time",
      policy: :city
    },
    "America/Chihuahua" => %{
      group: :chihuahua,
      from: ~U[2022-10-30 08:00:00Z],
      peer: "America/Mexico_City",
      name: "Chihuahua Time",
      policy: :city
    },
    "America/Ojinaga" => %{
      group: :ojinaga,
      from: ~U[2022-10-30 08:00:00Z],
      peer: "America/Chicago",
      name: "Ojinaga Time",
      policy: :city
    },
    "America/Mazatlan" => %{
      group: :mazatlan,
      from: ~U[2022-10-30 08:00:00Z],
      peer: "America/Hermosillo",
      name: "Mazatlán Time",
      policy: :city
    },
    "Antarctica/Casey" => %{
      group: :casey,
      from: ~U[2023-03-08 16:00:00Z],
      peer: "Australia/Perth",
      name: "Casey Time",
      policy: :city
    },
    "Asia/Almaty" => %{
      group: :east_kazakhstan,
      from: ~U[2024-02-29 18:00:00Z],
      peer: "Asia/Aqtobe",
      name: "East Kazakhstan Time",
      policy: :city
    },
    "Asia/Qostanay" => %{
      group: :east_kazakhstan,
      from: ~U[2024-02-29 18:00:00Z],
      peer: "Asia/Aqtobe",
      name: "East Kazakhstan Time",
      policy: :city
    },
    "America/Scoresbysund" => %{
      group: :east_greenland,
      from: ~U[2024-03-31 01:00:00Z],
      peer: "America/Nuuk",
      name: "East Greenland Time",
      policy: :city
    }
  }

  def rule_id(zone) do
    if Map.has_key?(@display_names, zone.name), do: zone.name, else: zone.canonical_name
  end

  def resolve(id, datetime, until, offset) do
    alternate_rule(id, datetime) || regional_rule(id, datetime, until, offset)
  end

  def apply_rule(zone, %{policy: :generic_only}, name) do
    %{zone | generic_long_name: name}
  end

  def apply_rule(zone, %{policy: policy}, name) when policy in [:both_names, :city] do
    %{zone | generic_long_name: name, long_name: name}
  end

  def apply_rule(zone, %{policy: :seasonal} = rule, name) do
    abbreviation = if zone.dst, do: rule.daylight, else: rule.standard
    %{zone | generic_long_name: name, abbreviation: abbreviation}
  end

  def apply_rule(zone, %{policy: :fixed} = rule, name) do
    %{zone | generic_long_name: name, long_name: name, abbreviation: rule.abbreviation}
  end

  defp regional_rule(id, datetime, until, offset) do
    if rule = @display_names[id] do
      if DateTime.compare(datetime, rule.from) != :lt, do: match_clock(rule, until, offset)
    end
  end

  # A seasonal clock can match the fixed offset for only part of the year.
  defp match_clock(%{policy: :fixed, fixed_offset: offset} = rule, :max, offset), do: rule
  defp match_clock(%{policy: :fixed, fallback: policy} = rule, _, _), do: %{rule | policy: policy}
  defp match_clock(%{policy: :fixed}, _, _), do: nil
  defp match_clock(rule, _, _), do: rule

  defp alternate_rule(id, datetime) do
    with %{from: from, peer: peer} = rule <- @clock_peers[id],
         true <- DateTime.compare(datetime, from) != :lt,
         {:ok, peer} <- Zonex.canonical_name(peer) do
      {seconds, _} = DateTime.to_gregorian_seconds(datetime)
      year = DateTime.from_gregorian_seconds(seconds).year
      first = :calendar.datetime_to_gregorian_seconds({{year, 1, 1}, {0, 0, 0}})
      last = :calendar.datetime_to_gregorian_seconds({{year + 1, 1, 1}, {0, 0, 0}})
      start = max(first, elem(DateTime.to_gregorian_seconds(from), 0))
      if clocks_differ?(id, peer, start, last), do: rule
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
end
