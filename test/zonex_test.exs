defmodule ZonexTest do
  @moduledoc false

  use ExUnit.Case
  doctest Zonex

  test "includes only canonical zones" do
    Enum.each(all_canonical(), fn %{name: name} ->
      assert Tzdata.canonical_zone?(name)
    end)
  end

  test "canonical zones sharing an English generic name follow the same clock schedule" do
    # Keep the first full year after the 2026 changes as a regression case.
    year = max(2027, Date.utc_today().year)

    for year <- Enum.uniq([2027 | Enum.to_list(year..(year + 4))]) do
      start = DateTime.new!(Date.new!(year, 1, 1), ~T[00:00:00])
      first = elem(DateTime.to_gregorian_seconds(start), 0)
      last = :calendar.datetime_to_gregorian_seconds({{year + 1, 1, 1}, {0, 0, 0}})

      collisions =
        Zonex.list_canonical(start, locale: :en)
        |> Enum.group_by(& &1.generic_long_name, & &1.name)
        |> Enum.reject(fn {_label, ids} ->
          length(Enum.uniq_by(ids, &clock_schedule(&1, first, last))) == 1
        end)

      assert collisions == [], "Different clock schedules in #{year}: #{inspect(collisions)}"
    end
  end

  test "English qualifiers change only the generic name from the regional transition" do
    id = "America/Mexico_City"
    assert Zonex.get_canonical!(id, ~U[2022-10-30 06:59:59Z]).generic_long_name == "Central Time"
    zone = Zonex.get_canonical!(id, ~U[2022-10-30 07:00:00Z])
    assert zone.generic_long_name == "Central Time (Mexico)"
    assert zone.meta_zone.long.generic == "Central Time"
    assert zone.long_name == "Central Standard Time"
    assert zone.abbreviation == "CST"

    instant = ~U[2027-07-01 00:00:00Z]
    assert Zonex.get_canonical!("America/Ojinaga", instant).generic_long_name == "Central Time"
    assert Zonex.get_canonical!("US/Arizona", instant).generic_long_name == "Arizona Time"
    french = Zonex.get_canonical!(id, instant, locale: :fr)
    assert french.generic_long_name == french.meta_zone.long.generic
  end

  test "aliases don't include canonical names" do
    Enum.each(all_canonical(), fn %{aliases: aliases} ->
      Enum.each(aliases, fn aliaz ->
        refute Tzdata.canonical_zone?(aliaz)
      end)
    end)
  end

  test "legacy zones aren't golden" do
    refute Zonex.get_canonical!("CST6CDT", now()).golden
  end

  test "excludes legacy zones from aliases" do
    refute "Cuba" in Zonex.get_canonical!("America/Havana", now()).aliases
  end

  test "flags legacy zones" do
    # Recent Tzdata releases link these names to non-legacy zones.
    for name <- ["EST", "CST6CDT"] do
      assert Zonex.get_canonical!(name, now()).legacy == Tzdata.canonical_zone?(name)
    end

    refute Zonex.get_canonical!("America/Chicago", now()).legacy
  end

  test "uses offset relative to given date" do
    assert Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z]).offset == -21_600
    assert Zonex.get_canonical!("America/Chicago", ~U[2022-06-01 00:00:00Z]).offset == -18_000
  end

  test "formats offsets" do
    assert Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z]).formatted_offset ==
             "-06:00"

    assert Zonex.get_canonical!("America/Chicago", ~U[2022-06-01 00:00:00Z]).formatted_offset ==
             "-05:00"
  end

  test "includes meta zone info" do
    %{meta_zone: meta_zone} =
      zone = Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z])

    assert meta_zone.name == "America_Central"
    assert meta_zone.territories == ["001"]
    assert meta_zone.long.generic == "Central Time"
    assert meta_zone.long.standard == "Central Standard Time"
    assert meta_zone.long.daylight == "Central Daylight Time"
    assert meta_zone.long.current == "Central Standard Time"
    assert meta_zone.short.generic == "CT"
    assert meta_zone.short.standard == "CST"
    assert meta_zone.short.daylight == "CDT"
    assert meta_zone.short.current == "CST"
    refute zone.dst

    # In DST...
    zone = Zonex.get_canonical!("America/Chicago", ~U[2022-06-01 00:00:00Z])
    assert zone.meta_zone.long.current == "Central Daylight Time"
    assert zone.meta_zone.short.current == "CDT"
    assert zone.dst

    # On the boundary, uses UTC time...
    zone = Zonex.get_canonical!("Europe/Copenhagen", ~U[2015-10-25 02:40:00Z])
    assert zone.meta_zone.long.current == "Central European Standard Time"
    refute zone.dst
  end

  test "determines whether a zone observes DST during a year" do
    assert Zonex.observes_dst?("America/Denver", 2022)
    refute Zonex.observes_dst?("America/Phoenix", 2022)

    # Southern hemisphere...
    assert Zonex.observes_dst?("Australia/Sydney", 2022)

    # Morocco observes negative DST during Ramadan, from late March to early May in 2022...
    assert Zonex.observes_dst?("Africa/Casablanca", 2022)

    # Brazil abolished DST after the period that ended in February 2019...
    assert Zonex.observes_dst?("America/Sao_Paulo", 2019)
    refute Zonex.observes_dst?("America/Sao_Paulo", 2020)

    # Aliases resolve, and unknown zones don't observe DST...
    assert Zonex.observes_dst?("US/Mountain", 2022)
    refute Zonex.observes_dst?("Not/AZone", 2022)
    refute Zonex.observes_dst?("Not/AZone", 2100)
  end

  test "treats summer as daylight time in zones with negative DST" do
    # Tzdata expresses Irish winter time as negative DST, but CLDR names
    # summer as daylight time ("Irish Standard Time")...
    zone = Zonex.get_canonical!("Europe/Dublin", ~U[2022-01-15 00:00:00Z])
    refute zone.dst
    assert zone.long_name == "Greenwich Mean Time"

    zone = Zonex.get_canonical!("Europe/Dublin", ~U[2022-07-15 00:00:00Z])
    assert zone.dst
    assert zone.long_name == "Irish Standard Time"

    assert Zonex.observes_dst?("Europe/Dublin", 2022)
  end

  test "determines the best long name" do
    # Current meta zone name if available
    zone = Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z])
    assert zone.long_name == "Central Standard Time"
    assert zone.exemplar_city == "Chicago"

    zone = Zonex.get_canonical!("Europe/London", ~U[2022-06-01 00:00:00Z])
    assert zone.long_name == "British Summer Time"

    # Mendoza has a gap in its CLDR history from May to September 2004.
    zone = Zonex.get_canonical!("America/Argentina/Mendoza", ~U[2004-06-01 00:00:00Z])
    assert zone.long_name == "America/Argentina/Mendoza"

    zone = Zonex.get_canonical!("America/Argentina/Mendoza", ~U[2022-06-01 00:00:00Z])
    assert zone.long_name == "Argentina Standard Time"

    # Generic name for UTC
    zone = Zonex.get_canonical!("Etc/UTC", ~U[2022-01-01 00:00:00Z])
    assert zone.long_name == "Coordinated Universal Time"
  end

  test "resolves current and historical names across Mexico's 2022 changes" do
    assert Zonex.get_canonical!("America/Ojinaga", now()).generic_long_name == "Mountain Time"

    assert Zonex.get_canonical!("America/Chihuahua", now()).generic_long_name ==
             "Mexican Pacific Time"

    summer = ~U[2027-07-01 00:00:00Z]
    assert Zonex.get_canonical!("America/Ojinaga", summer).long_name == "Central Daylight Time"
    assert Zonex.get_canonical!("America/Chihuahua", summer).long_name == "Central Standard Time"

    assert Zonex.get_canonical!("America/Ciudad_Juarez", summer).long_name ==
             "Mountain Daylight Time"
  end

  test "preserves localized names for the British and Irish metazones" do
    assert Zonex.get_canonical!("Europe/London", now()).generic_long_name == "British Time"
    assert Zonex.get_canonical!("Europe/Dublin", now()).generic_long_name == "Irish Time"

    assert Zonex.get_canonical!("Europe/Dublin", now(), locale: :fr).long_name ==
             "heure d’été irlandaise"
  end

  test "regional English names start with the current clock rules and keep local abbreviations" do
    for {id, from, previous, label, abbr, offset} <- [
          {"Africa/Algiers", ~U[1981-05-01 00:00:00Z], "Western European Time", "Algeria Time",
           "CET", 3600},
          {"Africa/Tunis", ~U[2008-10-26 01:00:00Z], "Central European Time", "Tunisia Time",
           "CET", 3600},
          {"Africa/Tripoli", ~U[2013-10-25 00:00:00Z], "Central European Time", "Libya Time",
           "EET", 7200},
          {"Europe/Kaliningrad", ~U[2014-10-25 23:00:00Z], "Further-eastern European Time",
           "Kaliningrad Time", "EET", 7200},
          {"Antarctica/Troll", ~U[2005-02-12 00:00:00Z], "Greenwich Mean Time",
           "Troll Station Time", "+00", 0}
        ] do
      prior = Zonex.get_canonical!(id, DateTime.add(from, -1))
      assert prior.generic_long_name == previous
      assert prior.long_name == prior.meta_zone.long.current

      zone = Zonex.get_canonical!(id, from)
      assert {zone.generic_long_name, zone.long_name} == {label, label}
      assert {zone.abbreviation, zone.offset} == {abbr, offset}
      assert zone in Zonex.list_canonical(from)

      french = Zonex.get_canonical!(id, ~U[2027-01-01 00:00:00Z], locale: :fr)
      assert french.long_name == french.meta_zone.long.current
      refute french.generic_long_name == label
    end
  end

  test "Troll Station keeps its name through its two-hour clock change" do
    for {instant, abbr, offset} <- [
          {~U[2027-03-28 00:59:59Z], "+00", 0},
          {~U[2027-03-28 01:00:00Z], "+02", 7200}
        ] do
      zone = Zonex.get_canonical!("Antarctica/Troll", instant)
      assert zone.generic_long_name == "Troll Station Time"
      assert zone.long_name == "Troll Station Time"
      assert {zone.abbreviation, zone.offset} == {abbr, offset}
      assert zone.meta_zone.name == "GMT"
    end
  end

  test "fixed-offset Chilean and Canadian names take effect in lookups and lists" do
    for {id, from, old, summer, short, label, abbr} <- [
          {"America/Punta_Arenas", ~U[2016-12-04 03:00:00Z], "Chile Time", "Chile Summer Time",
           "-03", "Magallanes Time", "UTC−3"},
          {"America/Coyhaique", ~U[2025-03-20 03:00:00Z], "Chile Time", "Chile Summer Time",
           "-03", "Aysén Time", "UTC−3"},
          {"America/Winnipeg", ~U[2026-11-01 07:00:00Z], "Central Time", "Central Daylight Time",
           "CDT", "Manitoba Standard Time", "MBT"},
          {"America/Edmonton", ~U[2026-11-01 08:00:00Z], "Mountain Time",
           "Mountain Daylight Time", "MDT", "Alberta Time", "ABT"},
          {"America/Inuvik", ~U[2026-11-01 08:00:00Z], "Mountain Time", "Mountain Daylight Time",
           "MDT", "Northwest Territories Time", "NTT"},
          {"America/Vancouver", ~U[2026-11-01 09:00:00Z], "Pacific Time", "Pacific Daylight Time",
           "PDT", "Pacific Time (British Columbia)", "PCT"}
        ] do
      before = DateTime.add(from, -1)
      assert {:ok, prior} = Zonex.get_canonical(id, before)

      assert {prior.generic_long_name, prior.long_name, prior.abbreviation} ==
               {old, summer, short}

      assert prior in Zonex.list_canonical(before)

      zone = Zonex.get_canonical!(id, from)
      assert {zone.generic_long_name, zone.long_name, zone.abbreviation} == {label, label, abbr}
      assert zone in Zonex.list_canonical(from)
      assert zone.zone == Timex.Timezone.get(id, from)
      assert zone.offset == prior.offset
      refute zone.dst
    end
  end

  test "Morocco and Western Sahara use local names from the return to GMT" do
    before = ~U[2026-09-20 00:59:59Z]
    from = ~U[2026-09-20 01:00:00Z]

    for {id, old, label} <- [
          {"Africa/Casablanca", "Morocco Standard Time", "Morocco Time"},
          {"Africa/El_Aaiun", "Africa/El_Aaiun", "Western Sahara Time"}
        ] do
      prior = Zonex.get_canonical!(id, before)
      assert {prior.long_name, prior.offset} == {old, 3600}
      assert prior in Zonex.list_canonical(before)

      zone = Zonex.get_canonical!(id, from)
      assert {zone.generic_long_name, zone.long_name, zone.abbreviation} == {label, label, "GMT"}
      assert zone.offset == 0
      assert zone in Zonex.list_canonical(from)
      assert zone.meta_zone.name == "Europe_Western"
      refute zone.dst
    end
  end

  test "Santiago and Lisbon still change clocks while their former peers stay fixed" do
    for {instant, chile, portugal} <- [
          {~U[2027-01-15 12:00:00Z], {"Chile Summer Time", "CLST", -10_800}, {"WET", 0}},
          {~U[2027-07-15 12:00:00Z], {"Chile Standard Time", "CLT", -14_400}, {"WEST", 3600}}
        ] do
      zones = Map.new(Zonex.list_canonical(instant), &{&1.name, &1})
      santiago = zones["America/Santiago"]
      lisbon = zones["Europe/Lisbon"]
      assert santiago.generic_long_name == "Chile Time"
      assert {santiago.long_name, santiago.abbreviation, santiago.offset} == chile
      assert {lisbon.abbreviation, lisbon.offset} == portugal
      assert zones["America/Punta_Arenas"].offset == -10_800
      assert zones["America/Coyhaique"].offset == -10_800
      assert zones["Africa/Casablanca"].offset == 0
      assert zones["Africa/El_Aaiun"].offset == 0
    end
  end

  test "Chilean and Moroccan overrides leave localized and underlying names alone" do
    for id <-
          ~w(America/Santiago America/Punta_Arenas America/Coyhaique Africa/Casablanca Africa/El_Aaiun) do
      zone = Zonex.get_canonical!(id, ~U[2027-07-15 12:00:00Z], locale: :fr)
      assert zone.generic_long_name == zone.meta_zone.long.generic
      assert zone.long_name == zone.meta_zone.long.current
      assert zone.abbreviation == zone.zone.abbreviation
    end
  end

  test "Canadian offsets stay fixed through winter and summer" do
    for instant <- [~U[2026-12-01 00:00:00Z], ~U[2027-07-01 00:00:00Z]] do
      zones = Map.new(Zonex.list_canonical(instant), &{&1.name, &1})
      assert zones["America/Vancouver"].formatted_offset == "-07:00"
      assert zones["America/Edmonton"].formatted_offset == "-06:00"
      assert zones["America/Inuvik"].formatted_offset == "-06:00"
      assert zones["America/Winnipeg"].formatted_offset == "-05:00"
    end
  end

  test "US Pacific keeps seasonal names and abbreviations after the split" do
    id = "America/Los_Angeles"
    prior = Zonex.get_canonical!(id, ~U[2026-11-01 08:59:59Z])
    assert prior.generic_long_name == "Pacific Time"

    for {instant, name, abbr, offset} <- [
          {~U[2026-11-01 09:00:00Z], "Pacific Standard Time", "PST", "-08:00"},
          {~U[2027-07-01 00:00:00Z], "Pacific Daylight Time", "PDT", "-07:00"}
        ] do
      zone = Zonex.get_canonical!(id, instant, locale: "en-US")
      assert zone.generic_long_name == "Pacific Time (US)"
      assert {zone.long_name, zone.abbreviation, zone.formatted_offset} == {name, abbr, offset}
      assert zone in Zonex.list_canonical(instant)
      assert Zonex.get_canonical!("Canada/Pacific", instant).abbreviation == "PCT"
    end
  end

  test "Canadian aliases follow the canonical zone and respect the process locale" do
    instant = ~U[2026-12-01 00:00:00Z]
    zone = Zonex.get_canonical!("America/Vancouver", instant)
    assert zone == Zonex.get_canonical!("Canada/Pacific", instant)
    assert zone.meta_zone.name == "America_Pacific"
    assert zone.abbreviation == "PCT"

    french = Zonex.get_canonical!("Canada/Pacific", instant, locale: :fr)
    assert french.generic_long_name == "heure du Pacifique nord-américain"
    assert french.long_name == french.meta_zone.long.current
    assert french.abbreviation == french.zone.abbreviation
    Zonex.Cldr.put_locale(:fr)
    assert french == Zonex.get_canonical!("Canada/Pacific", instant)
    assert zone == Zonex.get_canonical!("Canada/Pacific", instant, locale: :en)
  end

  test "accepts a locale option" do
    %{meta_zone: meta_zone} =
      Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z], locale: :fr)

    assert %{
             long: %{generic: "heure du centre nord-américain"}
           } = meta_zone
  end

  test "includes a parsed zone struct" do
    Enum.each(all_canonical(), fn %{zone: zone} ->
      assert %Timex.TimezoneInfo{} = zone
    end)
  end

  test "uses CLDR aliases for names and territories without changing the IANA zone" do
    zone = Zonex.get_canonical!("Asia/Kolkata", now())
    assert zone == Zonex.get_canonical!("Asia/Calcutta", now())
    assert zone.name == "Asia/Kolkata"
    assert "Asia/Calcutta" in zone.aliases
    assert zone.formatted_offset == "+05:30"
    assert zone.meta_zone.name == "India"
    assert zone.golden
    assert zone.windows_zone.name == "India Standard Time"
    assert zone.exemplar_city == "Kolkata"

    french = Zonex.get_canonical!("Asia/Kolkata", now(), locale: :fr)
    assert french.long_name == "heure de l’Inde"
    assert french.exemplar_city == "Calcutta"
  end

  test "lists renamed zones and uses location names when English data is missing" do
    instant = ~U[2027-07-01 00:00:00Z]
    zones = Map.new(Zonex.list_canonical(instant), &{&1.name, &1})

    for {id, name} <- [
          {"America/Nuuk", "Greenland Summer Time"},
          {"America/Indiana/Indianapolis", "Eastern Daylight Time"},
          {"Asia/Kathmandu", "Nepal Time"},
          {"Europe/Kyiv", "Eastern European Summer Time"},
          {"Antarctica/Palmer", "Palmer Land Time"},
          {"Asia/Urumqi", "Ürümqi Time"}
        ] do
      assert zones[id].long_name == name
      assert zones[id] == Zonex.get_canonical!(id, instant)
    end

    assert Zonex.get_canonical!("Antarctica/Palmer", ~U[2015-07-01 00:00:00Z]).generic_long_name ==
             "Chile Time"
  end

  test "looks up aliases" do
    # Africa/Djibouti is an alias for Africa/Nairobi
    assert Zonex.get_canonical!("Africa/Djibouti", now()) ==
             Zonex.get_canonical!("Africa/Nairobi", now())
  end

  test "looks up legacy aliases that are excluded from Zone.aliases" do
    refute "Cuba" in Zonex.get_canonical!("America/Havana", now()).aliases

    assert Zonex.get_canonical!("Cuba", now()) ==
             Zonex.get_canonical!("America/Havana", now())

    assert Zonex.get_canonical!("GB", now()) ==
             Zonex.get_canonical!("Europe/London", now())
  end

  test "resolves CET whether it is canonical or a Tzdata link" do
    expected_name = Tzdata.links()["CET"] || "CET"

    assert {:ok, zone} = Zonex.get_canonical("CET", now())
    assert zone.name == expected_name
  end

  test "returns an error for unknown zone names" do
    assert Zonex.get_canonical("Not/AZone", now()) == {:error, :zone_not_found}
  end

  test "straddles the DST boundary" do
    name = "Europe/Copenhagen"

    # iex> DateTime.new(~D[2018-10-28], ~T[02:00:00], "Europe/Copenhagen")
    # {:ambiguous, #DateTime<2018-10-28 02:00:00+02:00 CEST Europe/Copenhagen>,
    # #DateTime<2018-10-28 02:00:00+01:00 CET Europe/Copenhagen>}
    before_fallback = ~U[2018-10-28 00:00:00Z]
    during_fallback = ~U[2018-10-28 00:30:00Z]
    after_fallback = ~U[2018-10-28 01:00:00Z]

    assert Zonex.get_canonical!(name, before_fallback).formatted_offset == "+02:00"
    assert Zonex.get_canonical!(name, during_fallback).formatted_offset == "+02:00"
    assert Zonex.get_canonical!(name, after_fallback).formatted_offset == "+01:00"

    # iex> DateTime.new(~D[2022-03-27], ~T[02:00:00], "Europe/Copenhagen")
    # {:gap, #DateTime<2022-03-27 01:59:59.999999+01:00 CET Europe/Copenhagen>,
    # #DateTime<2022-03-27 03:00:00+02:00 CEST Europe/Copenhagen>}
    before_springfwd = ~U[2022-03-27 00:00:00Z]
    during_springfwd = ~U[2022-03-27 00:30:00Z]
    after_springfwd = ~U[2022-03-27 01:00:00Z]

    assert Zonex.get_canonical!(name, before_springfwd).formatted_offset == "+01:00"
    assert Zonex.get_canonical!(name, during_springfwd).formatted_offset == "+01:00"
    assert Zonex.get_canonical!(name, after_springfwd).formatted_offset == "+02:00"
  end

  test "only includes territories for the current metazone" do
    # As an example, Asia/Oral has been in a number of different metazones over time:
    #
    #   <timezone type="Asia/Oral">
    #     <usesMetazone to="1991-12-15 20:00" mzone="Uralsk"/>
    #     <usesMetazone to="2004-10-30 22:00" from="1991-12-15 20:00" mzone="Oral"/>
    #     <usesMetazone from="2004-10-30 22:00" mzone="Kazakhstan_Western"/>
    #   </timezone>
    #
    # It was the golden zone for Oral...
    #
    #   <mapZone other="Oral" territory="001" type="Asia/Oral"/>
    #
    # But it is not the golden zone for Kazakhstan_Western:
    #
    #   <mapZone other="Kazakhstan_Western" territory="001" type="Asia/Aqtobe"/>
    #
    # So, we should not expect "001" to be in the territories list for Asia/Oral.
    zone = Zonex.get_canonical!("Asia/Oral", now())
    assert zone.meta_zone.name == "Kazakhstan_Western"
    refute Enum.member?(zone.meta_zone.territories, "001")

    zone = Zonex.get_canonical!("America/Chicago", now())
    assert zone.meta_zone.name == "America_Central"
    assert zone.meta_zone.territories == ["001"]
  end

  test "maps the 'UTC' time zone to 'Etc/UTC'" do
    assert Zonex.get_canonical!("UTC", now()).name == "Etc/UTC"
  end

  defp clock_schedule(id, first, last) do
    {:ok, periods} = Tzdata.periods(id)

    # Ignore changes to abbreviations or DST status that don't move the clock.
    for period <- periods,
        period.until.utc == :max or period.until.utc > first,
        period.from.utc == :min or period.from.utc < last do
      from = if period.from.utc == :min, do: first, else: max(first, period.from.utc)
      {from, period.utc_off + period.std_off}
    end
    |> Enum.dedup_by(&elem(&1, 1))
  end

  defp all_canonical do
    Zonex.list_canonical(now())
  end

  defp now do
    ~U[2022-06-01 00:00:00Z]
  end
end
