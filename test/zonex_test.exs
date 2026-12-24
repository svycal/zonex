defmodule ZonexTest do
  @moduledoc false

  use ExUnit.Case
  doctest Zonex

  defmodule EnglishOnly do
    @moduledoc false
    use Cldr,
      default_locale: "en",
      locales: ["en"],
      providers: [Cldr.TimeZoneName, Zonex.Localization]
  end

  test "a locale tag from another backend falls back to the configured default" do
    original = Application.fetch_env!(:zonex, :cldr_backend)
    on_exit(fn -> Application.put_env(:zonex, :cldr_backend, original) end)
    Application.put_env(:zonex, :cldr_backend, EnglishOnly)
    {:ok, french} = Zonex.Cldr.validate_locale(:fr)
    expected = Zonex.get("Europe/Paris", now(), locale: :en)
    assert Zonex.get("Europe/Paris", now(), locale: french) == expected
    Zonex.Cldr.put_locale(:fr)
    assert Zonex.get("Europe/Paris", now()) == expected
  end

  describe "get/3" do
    test "geographic aliases keep their own city even when CLDR merges identifiers" do
      for {id, city} <- [
            {"Europe/Uzhgorod", "Uzhgorod"},
            {"Europe/Zaporozhye", "Zaporozhye"},
            {"America/Rosario", "Rosario"},
            {"America/Fort_Wayne", "Fort Wayne"},
            {"Australia/Canberra", "Canberra"},
            {"Australia/Currie", "Currie"}
          ] do
        assert {:ok, zone} = Zonex.get(id, now())
        assert zone.exemplar_city == city
        assert zone.zone == Zonex.get_canonical!(id, now()).zone
      end
    end

    test "preserves every alias while using its canonical clock" do
      for instant <- [~U[2027-01-01 00:00:00Z], ~U[2027-07-01 00:00:00Z]] do
        zones = Map.new(Zonex.list_canonical(instant), &{&1.name, &1})

        for {name, target} <- Tzdata.links() do
          assert {:ok, zone} = Zonex.get(name, instant)
          assert zone.name == name
          assert zone.canonical_name == target
          refute zone.generic_long_name == name
          refute zone.long_name == name
          refute zone.canonical
          assert zone.legacy == Zonex.legacy?(name)
          assert zone.zone == zones[target].zone
          assert zone.offset == zones[target].offset
          assert zone.dst == zones[target].dst
        end
      end
    end

    test "uses local English labels for places sharing a clock" do
      labels = %{
        "America/Yellowknife" => "Northwest Territories Time",
        "America/Rainy_River" => "Central Time (Northwestern Ontario)",
        "America/Atikokan" => "Eastern Standard Time",
        "America/Coral_Harbour" => "Eastern Standard Time",
        "America/Cayman" => "Cayman Islands Time",
        "America/Creston" => "Mountain Standard Time",
        "America/Blanc-Sablon" => "Atlantic Standard Time",
        "Antarctica/DumontDUrville" => "Dumont d’Urville Time",
        "Antarctica/Syowa" => "Syowa Time",
        "Asia/Brunei" => "Brunei Time",
        "Asia/Kuala_Lumpur" => "Malaysia Time",
        "Indian/Christmas" => "Christmas Island Time",
        "Indian/Cocos" => "Cocos Islands Time",
        "Indian/Kerguelen" => "French Southern & Antarctic Time",
        "Indian/Mahe" => "Seychelles Time",
        "Indian/Reunion" => "Réunion Time",
        "Pacific/Chuuk" => "Chuuk Time",
        "Pacific/Truk" => "Chuuk Time",
        "Pacific/Yap" => "Chuuk Time",
        "Pacific/Funafuti" => "Tuvalu Time",
        "Pacific/Majuro" => "Marshall Islands Time",
        "Pacific/Pohnpei" => "Pohnpei Time",
        "Pacific/Ponape" => "Pohnpei Time",
        "Pacific/Wake" => "Wake Island Time",
        "Pacific/Wallis" => "Wallis & Futuna Time"
      }

      for {id, label} <- labels do
        assert {:ok, zone} = Zonex.get(id, ~U[2027-01-01 00:00:00Z], locale: "en-US")
        assert zone.generic_long_name == label
      end
    end

    test "keeps Canadian labels local across the skipped fall transition" do
      for {id, instant, previous, abbreviation, translated} <- [
            {"America/Yellowknife", ~U[2026-11-01 08:00:00Z], "Mountain Time", "NTT",
             "heure des Rocheuses (Territoires du Nord-Ouest)"},
            {"America/Rainy_River", ~U[2026-11-01 07:00:00Z], "Central Time", "UTC−5",
             "heure du centre nord-américain (Ontario)"}
          ] do
        assert {:ok, before} = Zonex.get(id, DateTime.add(instant, -1))
        assert before.generic_long_name == previous
        assert {:ok, zone} = Zonex.get(id, instant)
        assert zone.abbreviation == abbreviation
        assert zone.long_name == zone.generic_long_name
        assert zone.offset == before.offset
        assert {:ok, french} = Zonex.get(id, instant, locale: :fr)
        assert french.abbreviation == abbreviation
        assert french.generic_long_name == translated
      end
    end

    test "localizes the requested place without changing canonical lookups" do
      instant = ~U[2027-01-01 00:00:00Z]
      id = "Asia/Kuala_Lumpur"
      assert {:ok, local} = Zonex.get(id, instant, locale: :fr)
      assert local.long_name == "heure de la Malaisie"
      assert local.meta_zone.name == "Malaysia"
      assert local.exemplar_city == "Kuala Lumpur"
      assert {:ok, canonical} = Zonex.get_canonical(id, instant)
      assert canonical.name == "Asia/Singapore"
      assert canonical.generic_long_name == "Singapore Standard Time"
      assert Zonex.get(canonical.name, instant) == {:ok, canonical}
      assert Zonex.get("Not/AZone", instant) == {:error, :zone_not_found}
    end

    test "prefers the requested Windows mapping and falls back to the canonical one" do
      instant = ~U[2027-01-01 00:00:00Z]
      assert {:ok, reykjavik} = Zonex.get("Atlantic/Reykjavik", instant)
      assert reykjavik.windows_zone.name == "Greenwich Standard Time"
      assert is_nil(Zonex.get_canonical!("Atlantic/Reykjavik", instant).windows_zone)
      assert {:ok, pacific} = Zonex.get("US/Pacific", instant)
      assert pacific.windows_zone.name == "Pacific Standard Time"
    end
  end

  test "includes only canonical zones" do
    Enum.each(all_canonical(), fn %{name: name} ->
      assert Tzdata.canonical_zone?(name)
    end)
  end

  test "canonical_name resolves every IANA identifier without an instant" do
    for id <- Tzdata.canonical_zone_list() do
      assert Zonex.canonical_name(id) == {:ok, id}
    end

    for {id, target} <- Tzdata.links() do
      assert Zonex.canonical_name(id) == {:ok, target}
    end
  end

  describe "list_locations/2" do
    test "keeps every geographic zone and UTC in canonical order" do
      instant = ~U[2027-01-01 00:00:00Z]

      for locale <- Zonex.Cldr.known_locale_names() do
        locations = Zonex.list_locations(instant, locale: locale)

        expected =
          Zonex.list_canonical(instant, locale: locale)
          |> Enum.filter(&(&1.name == "Etc/UTC" or &1.name =~ ~r{^(?!Etc/)[^/]+/}))

        assert locations == expected
        assert for(zone <- locations, is_nil(zone.exemplar_city), do: zone.name) == ["Etc/UTC"]
      end
    end

    test "fills missing cities without replacing localized names" do
      instant = ~U[2027-01-01 00:00:00Z]
      cities = Map.new(Zonex.list_locations(instant), &{&1.name, &1.exemplar_city})
      assert cities["Asia/Amman"] == "Amman"
      assert cities["Asia/Damascus"] == "Damascus"
      assert cities["Australia/Eucla"] == "Eucla"
      assert cities["Pacific/Bougainville"] == "Bougainville"
      assert Zonex.get_canonical!("Asia/Amman", instant, locale: :ja).exemplar_city == "アンマン"
    end
  end

  describe "list_groups/2" do
    test "saved locations replace the default without losing members or duplicating rows" do
      for {instant, abbreviation} <- [
            {~U[2027-01-15 12:00:00Z], "EST"},
            {~U[2027-07-15 12:00:00Z], "EDT"}
          ] do
        groups = Zonex.list_groups(instant)
        eastern = Enum.find(groups, &(&1.representative.name == "America/New_York"))
        assert "Detroit" in eastern.search_terms
        assert "Eastern Time" in eastern.search_terms
        assert abbreviation in eastern.search_terms
        assert "Toronto" in eastern.search_terms

        opts = [preferred: ~w(America/Toronto America/New_York)]
        saved = Zonex.list_groups(instant, opts)
        assert Enum.map(saved, & &1.representative) == Zonex.list_representative(instant, opts)
        assert length(saved) == length(groups)
        by_id = Map.new(saved, &{&1.representative.name, &1})
        refute by_id["America/New_York"]
        assert MapSet.new(by_id["America/Toronto"].members) == MapSet.new(eastern.members)

        members = Enum.flat_map(saved, & &1.members)
        ids = Enum.map(members, & &1.name)
        assert ids == Enum.uniq(ids)
        refute "US/Eastern" in ids

        assert Enum.sort_by(Enum.filter(members, & &1.canonical), & &1.name) ==
                 Zonex.list_locations(instant)
      end
    end

    test "preferring each geographic alias replaces only its regional choice" do
      for instant <- [~U[2027-01-01 12:00:00Z], ~U[2027-07-01 12:00:00Z]] do
        groups = Zonex.list_groups(instant)
        defaults = Zonex.list_representative(instant)
        assert Enum.map(groups, & &1.representative) == defaults

        aliases = geographic_aliases(instant)
        members = for group <- groups, zone <- group.members, not zone.canonical, do: zone.name
        assert Enum.sort(members) == Enum.sort(Map.keys(aliases))

        regions = Enum.group_by(Zonex.list_locations(instant), & &1.generic_long_name)

        for {id, place} <- aliases do
          group = regional_group(groups, place)
          assert place in group.members, "#{id} missing from #{group.representative.name}"
          assert Enum.filter(groups, &(place.exemplar_city in &1.search_terms)) == [group]

          # Catch a new regional match even if its city isn't the default representative.
          peers = Map.get(regions, place.generic_long_name, [])
          assert peers -- group.members == [], "#{id} has a regional match in another group"

          saved = Zonex.list_groups(instant, preferred: [id])
          choices = Zonex.list_representative(instant, preferred: [id])
          assert Enum.map(saved, & &1.representative) == choices
          assert defaults -- choices == [group.representative]
          assert choices -- defaults == [place]
          assert Enum.count(choices, &(&1.generic_long_name == place.generic_long_name)) == 1

          selected = Enum.find(saved, &(&1.representative.name == id))
          assert hd(selected.members) == place
          assert MapSet.new(selected.members) == MapSet.new(group.members)
          assert MapSet.new(selected.search_terms) == MapSet.new(group.search_terms)
        end
      end
    end

    test "localized alias searches stay with their region across a full scheduling window" do
      start = ~U[2027-01-01 12:00:00Z]
      finish = ~U[2028-01-01 12:00:00Z]
      {first, _} = DateTime.to_gregorian_seconds(start)
      {last, _} = DateTime.to_gregorian_seconds(finish)
      aliases = geographic_aliases(start)

      for locale <- Zonex.Cldr.known_locale_names() do
        groups = Zonex.list_groups(start, locale: locale, until: finish)

        for group <- groups do
          clocks = Enum.uniq_by(group.members, & &1.canonical_name)
          schedules = Enum.map(clocks, &clock_schedule(&1.canonical_name, first, last))
          assert length(Enum.uniq(schedules)) == 1, group.representative.name
        end

        for {id, place} <- aliases do
          group = regional_group(groups, place)
          assert {:ok, local} = Zonex.get(id, start, locale: locale)
          assert local in group.members
          assert Enum.filter(groups, &(local.exemplar_city in &1.search_terms)) == [group]
          assert local.generic_long_name in group.search_terms
          assert id in group.search_member_ids[local.exemplar_city]
          assert id in group.search_member_ids[local.generic_long_name]
        end
      end
    end

    test "a preferred alias follows its clock through a temporary schedule split" do
      start = ~U[2006-01-01 00:00:00Z]
      opts = [preferred: ["America/Ensenada"], until: ~U[2009-07-01 00:00:00Z]]
      groups = Zonex.list_groups(start, opts)
      assert Enum.map(groups, & &1.representative) == Zonex.list_representative(start, opts)
      mexico = Enum.find(groups, &(&1.representative.name == "America/Ensenada"))
      assert "Tijuana" in mexico.search_terms
      refute "Los Angeles" in mexico.search_terms
      assert Enum.any?(groups, &(&1.representative.name == "America/Los_Angeles"))
    end

    test "seasonal searches preserve ambiguous matches and the displayed season" do
      for {instant, pacific, eastern} <- [
            {~U[2027-01-01 12:00:00Z], "PST", "EST"},
            {~U[2027-07-01 12:00:00Z], "PDT", "EDT"}
          ] do
        groups = Zonex.list_groups(instant)
        by_id = Map.new(groups, &{&1.representative.name, &1})
        west = by_id["America/Los_Angeles"]
        east = by_id["America/New_York"]
        assert west.representative.abbreviation == pacific
        assert east.representative.abbreviation == eastern

        for term <- [
              "PT",
              "PST",
              "PDT",
              "Pacific Time",
              "Pacific Standard Time",
              "Pacific Daylight Time"
            ] do
          assert "America/Los_Angeles" in west.search_member_ids[term]
        end

        for term <- [
              "ET",
              "EST",
              "EDT",
              "Eastern Time",
              "Eastern Standard Time",
              "Eastern Daylight Time"
            ] do
          assert "America/New_York" in east.search_member_ids[term]
          assert "America/Detroit" in east.search_member_ids[term]
        end

        assert for(g <- groups, "PST" in g.search_terms, do: g.representative.name) ==
                 ~w(America/Los_Angeles Asia/Manila)

        assert for(
                 g <- groups,
                 Enum.any?(g.search_terms, &String.contains?(&1, "Pacific")),
                 do: g.representative.name
               ) ==
                 ~w(America/Los_Angeles America/Mazatlan America/Vancouver)

        for term <- ~w(PT PST PDT), do: refute(term in by_id["America/Vancouver"].search_terms)
        refute "EDT" in by_id["America/Panama"].search_terms
        refute "Eastern Daylight Time" in by_id["America/Panama"].search_terms
        refute "Philippine Summer Time" in by_id["Asia/Manila"].search_terms
        assert "AEST" in by_id["Australia/Sydney"].search_terms
        assert "AEDT" in by_id["Australia/Sydney"].search_terms
        refute "AEDT" in by_id["Australia/Brisbane"].search_terms
      end
    end

    test "exact cities prefer their own canonical ID unless a matching alias is preferred" do
      for instant <- [~U[2027-01-01 12:00:00Z], ~U[2027-07-01 12:00:00Z]] do
        defaults = Zonex.list_groups(instant)
        toronto = Zonex.list_groups(instant, preferred: ["America/Toronto"])

        for {city, canonical, saved} <- [
              {"Indianapolis", "America/Indiana/Indianapolis", "America/Indianapolis"},
              {"Louisville", "America/Kentucky/Louisville", "America/Louisville"},
              {"Kyiv", "Europe/Kyiv", "Europe/Kiev"}
            ] do
          for groups <- [defaults, toronto] do
            [group] = Enum.filter(groups, &(city in &1.search_terms))
            assert group.search_member_ids[city] == [canonical, saved]
            assert Zonex.search_target(group, city) == Zonex.get_canonical!(canonical, instant)
          end

          groups = Zonex.list_groups(instant, preferred: [saved])
          [group] = Enum.filter(groups, &(city in &1.search_terms))
          assert group.search_member_ids[city] == [saved, canonical]
          assert {:ok, Zonex.search_target(group, city)} == Zonex.get(saved, instant)
        end
      end
    end

    test "broad Pacific searches keep the representative across the 2026 label change" do
      for instant <- [
            ~U[2026-12-01 12:00:00Z],
            ~U[2027-01-01 12:00:00Z],
            ~U[2027-07-01 12:00:00Z]
          ],
          preferred <- [[], ["America/Tijuana"]] do
        groups = Zonex.list_groups(instant, preferred: preferred)
        [group] = Enum.filter(groups, &("Los Angeles" in &1.search_terms))

        for term <- ["PT", "PDT", "Pacific Time"] do
          assert term in group.search_terms
          assert Zonex.search_target(group, term) == nil
        end

        assert Zonex.search_target(group, "unknown") == nil
      end
    end

    test "regional names resolve to a matching member even with an unrelated saved location" do
      instant = ~U[2027-01-01 12:00:00Z]
      groups = Zonex.list_groups(instant, preferred: ["Asia/Brunei"])

      for {name, id} <- [
            {"Pohnpei Time", "Pacific/Pohnpei"},
            {"Chuuk Time", "Pacific/Chuuk"},
            {"Malaysia Time", "Asia/Kuching"},
            {"Yap", "Pacific/Yap"}
          ] do
        [group] = Enum.filter(groups, &(name in &1.search_terms))
        assert Zonex.search_target(group, name).name == id
      end

      preferred = ["Asia/Brunei", "Asia/Kuala_Lumpur"]
      groups = Zonex.list_groups(instant, preferred: preferred)
      [group] = Enum.filter(groups, &("Malaysia Time" in &1.search_terms))
      assert group.representative.name == "Asia/Brunei"
      assert Zonex.search_target(group, "Malaysia Time").name == "Asia/Kuala_Lumpur"
    end

    for instant <- [~U[2027-01-01 12:00:00Z], ~U[2027-07-01 12:00:00Z]] do
      test "localized cities and regional names round trip for every preference at #{instant}" do
        instant = unquote(Macro.escape(instant))

        for locale <- Zonex.Cldr.known_locale_names() do
          groups = Zonex.list_groups(instant, locale: locale)
          assert_search_round_trips(groups)

          # Preferences are independent across groups. Exercise one member per group per pass.
          for ids <- preference_batches(groups) do
            saved = Zonex.list_groups(instant, locale: locale, preferred: ids)
            assert ids -- Enum.map(saved, & &1.representative.name) == []
            assert_search_round_trips(saved)
          end
        end
      end
    end

    test "search terms identify selectable members, including shared names and aliases" do
      for instant <- [~U[2027-01-01 12:00:00Z], ~U[2027-07-01 12:00:00Z]] do
        groups = Zonex.list_groups(instant)

        for {term, id, label} <- [
              {"Brunei", "Asia/Brunei", "Brunei Time"},
              {"Rainy River", "America/Rainy_River", "Central Time (Northwestern Ontario)"},
              {"Cayman", "America/Cayman", "Cayman Islands Time"}
            ] do
          assert [group] = Enum.filter(groups, &(term in &1.search_terms))
          assert group.search_member_ids[term] == [id]
          assert group.search_member_ids[label] == [id]
          assert {:ok, place} = Zonex.get(id, instant)
          assert place in group.members
          assert Zonex.search_target(group, label) == place
          assert place.generic_long_name == label
        end

        malaysia = Enum.find(groups, &(&1.representative.name == "Asia/Kuching"))
        assert malaysia.search_member_ids["Malaysia Time"] == ~w(Asia/Kuching Asia/Kuala_Lumpur)
      end
    end

    test "search terms use localized places and labels without indexing IANA paths" do
      groups = Zonex.list_groups(~U[2027-01-15 12:00:00Z], locale: :fr)
      terms = Map.new(groups, &{&1.representative.name, &1.search_terms})
      assert "Détroit" in terms["America/New_York"]
      assert "heure de l’Est nord-américain" in terms["America/New_York"]
      assert "heure de la Malaisie" in terms["Asia/Kuching"]
      assert "Kuala Lumpur" in terms["Asia/Kuching"]
      refute "Kuala Lumpur" in terms["Asia/Singapore"]
      assert "HNPM" in terms["America/Miquelon"]
      assert "HPM" in terms["America/Miquelon"]
      assert "HEPM" in terms["America/Miquelon"]
      assert "heure d’été de l’Est nord-américain" in terms["America/New_York"]

      for group <- groups do
        assert hd(group.members) == group.representative
        assert group.search_terms == Enum.uniq(group.search_terms)
        assert Enum.sort(group.search_terms) == Enum.sort(Map.keys(group.search_member_ids))
        refute Enum.any?(group.search_terms, &String.contains?(&1, "/"))
      end
    end

    test "a window splits members and their search terms at the exclusive boundary" do
      start = ~U[2026-07-01 00:00:00Z]
      split = ~U[2026-11-01 09:00:00Z]

      for {finish, together} <- [{split, true}, {DateTime.add(split, 1, :microsecond), false}] do
        groups = Zonex.list_groups(start, until: finish)

        assert Enum.map(groups, & &1.representative) ==
                 Zonex.list_representative(start, until: finish)

        pacific = Enum.find(groups, &(&1.representative.name == "America/Los_Angeles"))
        assert "Vancouver" in pacific.search_terms == together
        assert Enum.any?(pacific.members, &(&1.name == "America/Vancouver")) == together
      end
    end
  end

  describe "list_representative/2" do
    test "Morocco and Western Sahara stay distinct from Portugal under the active clock rules" do
      for instant <- [
            ~U[2027-01-01 00:00:00Z],
            ~U[2027-02-15 00:00:00Z],
            ~U[2027-07-01 00:00:00Z]
          ] do
        zones =
          Zonex.list_representative(instant, preferred: ["Europe/Lisbon", "Africa/Casablanca"])

        by_id = Map.new(zones, &{&1.name, &1})
        assert by_id["Europe/Lisbon"].generic_long_name == "Western European Time"

        for {id, label} <- [
              {"Africa/Casablanca", "Morocco Time"},
              {"Africa/El_Aaiun", "Western Sahara Time"}
            ] do
          zone = Map.fetch!(by_id, id)
          assert zone.generic_long_name == label
          assert zone.long_name == label

          expected =
            if zone.zone.until == :max and zone.offset == 0,
              do: "GMT",
              else: zone.zone.abbreviation

          assert zone.abbreviation == expected
        end
      end
    end

    test "a preferred city cannot hide another offset in the same historical metazone" do
      instant = ~U[2025-04-07 12:00:00Z]
      zones = Zonex.list_representative(instant, preferred: ["Europe/Athens", "Asia/Gaza"])
      assert Enum.any?(zones, &(&1.name == "Europe/Athens" and &1.offset == 10_800))
      assert Enum.any?(zones, &(&1.name == "Asia/Gaza" and &1.offset == 7200))
    end

    test "keeps the same canonical locations in every locale and localizes their labels" do
      instant = ~U[2027-01-01 00:00:00Z]
      english = Zonex.list_representative(instant, locale: :en)
      ids = Enum.map(english, & &1.name)
      assert ids == Enum.sort(Enum.uniq(ids))
      assert Enum.filter(ids, &String.starts_with?(&1, "Etc/")) == ["Etc/UTC"]
      refute Enum.any?(english, & &1.legacy)

      for locale <- Zonex.Cldr.known_locale_names() do
        canonical = Map.new(Zonex.list_canonical(instant, locale: locale), &{&1.name, &1})
        expected = Enum.map(ids, &Map.fetch!(canonical, &1))
        assert Zonex.list_representative(instant, locale: locale) == expected
      end
    end

    test "every group with multiple canonical locations has a reviewed default" do
      expected = ~w(
        Africa/Abidjan Africa/Lagos Africa/Maputo
        America/Anchorage America/Argentina/Buenos_Aires America/Chicago America/Dawson_Creek
        America/Denver America/Guatemala America/Halifax America/Los_Angeles America/Manaus
        America/Mazatlan America/Mexico_City America/New_York America/Nuuk America/Puerto_Rico
        America/Regina America/Rio_Branco America/Sao_Paulo America/Whitehorse
        Asia/Almaty Asia/Bangkok Asia/Gaza Asia/Jakarta Asia/Kamchatka Asia/Kolkata
        Asia/Krasnoyarsk Asia/Magadan Asia/Riyadh Asia/Seoul Asia/Shanghai Asia/Tashkent
        Asia/Vladivostok Asia/Yakutsk
        Australia/Adelaide Australia/Brisbane Australia/Perth Australia/Sydney
        Europe/Athens Europe/Lisbon Europe/Moscow Europe/Paris Europe/Samara
      )

      for instant <- [~U[2027-01-01 00:00:00Z], ~U[2027-07-01 00:00:00Z]] do
        defaults =
          for group <- Zonex.list_groups(instant),
              Enum.count(group.members, & &1.canonical) > 1,
              do: group.representative.name

        assert defaults == expected
      end
    end

    test "the first requested location wins over regional defaults and golden zones" do
      for instant <- [~U[2027-01-01 00:00:00Z], ~U[2027-07-01 00:00:00Z]] do
        defaults = Enum.map(Zonex.list_representative(instant), & &1.name)
        preferred = ~w(Unknown/Zone US/Eastern America/Detroit America/New_York
                       America/Barbados America/Bahia_Banderas America/Juneau
                       America/Belize Atlantic/Canary Europe/Bucharest)
        zones = Zonex.list_representative(instant, preferred: preferred, locale: :fr)
        ids = Enum.map(zones, & &1.name)

        assert defaults -- ids ==
                 ~w(America/Anchorage America/Guatemala America/Mexico_City
                                     America/New_York America/Puerto_Rico Europe/Athens Europe/Lisbon)

        assert ids -- defaults ==
                 ~w(America/Bahia_Banderas America/Barbados America/Belize
                                     America/Detroit America/Juneau Atlantic/Canary Europe/Bucharest)
      end
    end

    test "splits regional groups at the effective instant" do
      instant = ~U[2026-11-01 09:00:00Z]
      prior = Zonex.list_representative(DateTime.add(instant, -1))
      refute Enum.any?(prior, &(&1.name == "America/Vancouver"))
      ids = Enum.map(Zonex.list_representative(instant), & &1.name)
      assert "America/Vancouver" in ids
      assert "America/Los_Angeles" in ids
      refute "America/Tijuana" in ids
    end

    test "Los Angeles represents Tijuana but not Vancouver in winter and summer" do
      for instant <- [~U[2026-12-01 00:00:00Z], ~U[2027-07-01 00:00:00Z]] do
        defaults = Zonex.list_representative(instant)
        tijuana = Zonex.get_canonical!("America/Tijuana", instant)
        assert tijuana.generic_long_name == "Pacific Time"
        assert Zonex.get_canonical!("America/Vancouver", instant) in defaults
        preferred = Zonex.list_representative(instant, preferred: ["America/Tijuana"])
        assert defaults -- preferred == [Zonex.get_canonical!("America/Los_Angeles", instant)]
        assert preferred -- defaults == [tijuana]
      end
    end

    test "Tijuana and Los Angeles remain separate during their different 2009 DST starts" do
      instant = ~U[2009-03-20 00:00:00Z]
      zones = Zonex.list_representative(instant, preferred: ["America/Tijuana"])
      assert Zonex.get_canonical!("America/Tijuana", instant) in zones
      assert Zonex.get_canonical!("America/Los_Angeles", instant) in zones
    end

    test "only splits clocks for changes strictly before the end of the window" do
      start = ~U[2026-07-01 00:00:00Z]
      split = ~U[2026-11-01 09:00:00Z]
      vancouver = Zonex.get_canonical!("America/Vancouver", start)
      before = Zonex.list_representative(start, until: split)
      refute vancouver in before
      after_split = Zonex.list_representative(start, until: DateTime.add(split, 1, :microsecond))
      assert after_split -- before == [vancouver]
      assert before -- after_split == []
    end

    test "catches temporary differences even when the start and end offsets agree" do
      start = ~U[2006-01-01 00:00:00Z]
      preferred = ~w(America/Tijuana America/Los_Angeles)
      opts = [preferred: preferred, locale: :fr]
      angeles = Zonex.get_canonical!("America/Los_Angeles", start, locale: :fr)
      # Both changes in 2006 match. Only the US moved its DST dates in 2007.
      refute angeles in Zonex.list_representative(start, [
               {:until, ~U[2007-01-01 00:00:00Z]} | opts
             ])

      zones = Zonex.list_representative(start, [{:until, ~U[2009-07-01 00:00:00Z]} | opts])
      assert angeles in zones
      assert Zonex.get_canonical!("America/Tijuana", start, locale: :fr) in zones
    end

    test "keeps regional choices and preferred cities across a multi-year window" do
      start = ~U[2027-07-01 00:00:00Z]
      finish = ~U[2030-07-01 00:00:00Z]
      preferred = ~w(America/Tijuana America/Los_Angeles America/Swift_Current Europe/Athens)
      zones = Zonex.list_representative(start, until: finish, preferred: preferred, locale: :es)
      ids = Enum.map(zones, & &1.name)
      assert ids == Enum.sort(Enum.uniq(ids))

      for id <- ~w(Etc/UTC America/Tijuana America/Vancouver America/Swift_Current
                   America/Guatemala America/Phoenix America/Inuvik America/Jamaica America/Panama
                   America/Punta_Arenas Africa/Tunis Africa/El_Aaiun Europe/Kaliningrad
                   Africa/Cairo Europe/Athens) do
        assert id in ids
      end

      refute "America/Los_Angeles" in ids
      refute "America/Regina" in ids
    end

    test "requires a later DateTime when until is supplied" do
      start = ~U[2027-01-01 00:00:00Z]

      for finish <- [nil, ~D[2027-02-01], start, DateTime.add(start, -1)] do
        assert_raise ArgumentError, ~r/:until/, fn ->
          Zonex.list_representative(start, until: finish)
        end
      end
    end

    test "accepts the last covered window but rejects incomplete schedules before lookup" do
      start = ~U[2027-01-01 00:00:00Z]

      limit =
        Zonex.list_locations(start)
        |> Enum.map(fn zone ->
          {:ok, periods} = Tzdata.periods(zone.name)
          List.last(periods).until.utc
        end)
        |> Enum.min()
        |> DateTime.from_gregorian_seconds()

      assert Zonex.list_representative(start, until: limit) != []

      for {first, finish} <- [
            {start, DateTime.add(limit, 1, :microsecond)},
            {start, ~U[2100-01-01 00:00:00Z]},
            {~U[2072-05-01 00:00:00Z], ~U[2100-01-01 00:00:00Z]}
          ] do
        error =
          assert_raise ArgumentError, fn -> Zonex.list_representative(first, until: finish) end

        assert error.message =~ ":until"
        assert error.message =~ DateTime.to_iso8601(limit)
      end
    end
  end

  test "canonical zones sharing a generic name follow the same clock schedule in each locale" do
    year = max(2027, Date.utc_today().year)

    for year <- Enum.uniq([2027 | Enum.to_list(year..(year + 4))]),
        locale <- Zonex.Cldr.known_locale_names() do
      start = DateTime.new!(Date.new!(year, 1, 1), ~T[00:00:00])
      first = elem(DateTime.to_gregorian_seconds(start), 0)
      last = :calendar.datetime_to_gregorian_seconds({{year + 1, 1, 1}, {0, 0, 0}})

      collisions =
        Zonex.list_canonical(start, locale: locale)
        |> Enum.group_by(& &1.generic_long_name, & &1.name)
        |> Enum.reject(fn {_label, ids} ->
          length(Enum.uniq_by(ids, &clock_schedule(&1, first, last))) == 1
        end)

      assert collisions == [],
             "Different clock schedules in #{locale}, #{year}: #{inspect(collisions)}"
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
    assert french.generic_long_name == "heure du centre nord-américain (Mexique)"
    assert french.long_name == french.meta_zone.long.current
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
    for name <- ["EST", "CST6CDT"] do
      assert Zonex.get_canonical!(name, now()).legacy == Tzdata.canonical_zone?(name)
    end

    refute Zonex.get_canonical!("America/Chicago", now()).legacy
  end

  test "POSIX zones keep localized seasonal names and their own identifiers" do
    for {id, region, french} <- [
          {"CST6CDT", "Central", "du centre nord-américain"},
          {"EST5EDT", "Eastern", "de l’Est nord-américain"},
          {"MST7MDT", "Mountain", "des Rocheuses"},
          {"PST8PDT", "Pacific", "du Pacifique nord-américain"}
        ],
        {instant, season, translated} <- [
          {~U[2027-01-01 00:00:00Z], "Standard", "normale"},
          {~U[2027-07-01 00:00:00Z], "Daylight", "d’été"}
        ] do
      zone = Zonex.get_canonical!(id, instant)
      assert zone.name == id
      assert zone.generic_long_name == "#{region} Time"
      assert zone.long_name == "#{region} #{season} Time"

      assert Zonex.get_canonical!(id, instant, locale: :fr).long_name ==
               "heure #{translated} #{french}"
    end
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
      assert french.long_name == french.generic_long_name
      refute french.generic_long_name == french.meta_zone.long.generic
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

  test "English picker names match direct lookups in winter and summer" do
    for {instant, adak_offset} <- [
          {~U[2027-01-15 00:00:00Z], "-10:00"},
          {~U[2027-07-15 00:00:00Z], "-09:00"}
        ] do
      picker = Map.new(Zonex.list_representative(instant), &{&1.name, &1})

      for {id, name, offset} <- [
            {"Pacific/Honolulu", "Hawaii Time", "-10:00"},
            {"America/Adak", "Aleutian Time", adak_offset},
            {"Australia/Eucla", "Australian Central Western Time", "+08:45"},
            {"America/Winnipeg", "Manitoba Time", "-05:00"},
            {"Pacific/Apia", "Samoa Time (Apia)", "+13:00"},
            {"Pacific/Pago_Pago", "American Samoa Time", "-11:00"}
          ] do
        zone = Zonex.get_canonical!(id, instant)
        assert {zone.generic_long_name, zone.formatted_offset} == {name, offset}
        assert picker[id] == zone
      end
    end
  end

  test "fixed-offset Chilean and Canadian names take effect in lookups and lists" do
    for {id, from, old, summer, short, label, abbr} <- [
          {"America/Punta_Arenas", ~U[2016-12-04 03:00:00Z], "Chile Time", "Chile Summer Time",
           "-03", "Magallanes Time", "UTC−3"},
          {"America/Coyhaique", ~U[2025-03-20 03:00:00Z], "Chile Time", "Chile Summer Time",
           "-03", "Aysén Time", "UTC−3"},
          {"America/Winnipeg", ~U[2026-11-01 07:00:00Z], "Central Time", "Central Daylight Time",
           "CDT", "Manitoba Time", "MBT"},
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
      assert prior.zone.until == from
      assert zone.zone.from == from
      assert zone.zone.until == :max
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

  test "localized labels distinguish fixed clocks and preserve seasonal names" do
    instant = ~U[2027-07-15 12:00:00Z]

    for {id, label, abbreviation} <- [
          {"America/Punta_Arenas", "heure du Chili (Punta Arenas)", "UTC−3"},
          {"America/Coyhaique", "heure du Chili (Coyhaique)", "UTC−3"},
          {"Africa/Casablanca", "heure : Maroc", "GMT"},
          {"Africa/El_Aaiun", "heure : Sahara occidental", "GMT"}
        ] do
      zone = Zonex.get_canonical!(id, instant, locale: :fr)

      assert {zone.generic_long_name, zone.long_name, zone.abbreviation} ==
               {label, label, abbreviation}
    end

    chile = Zonex.get_canonical!("America/Santiago", instant, locale: :fr)
    assert chile.generic_long_name == "heure du Chili"
    assert chile.long_name == chile.meta_zone.long.current
    assert chile.abbreviation == "CLT"
  end

  @tag :capture_log
  test "the dependency's seasonal Manitoba rules keep standard and daylight names" do
    bundled = Application.fetch_env!(:tzdata, :data_dir)

    on_exit(fn ->
      Application.stop(:tzdata)
      Application.put_env(:tzdata, :data_dir, bundled)
      Application.start(:tzdata)
    end)

    :ok = Application.stop(:tzdata)
    Application.delete_env(:tzdata, :data_dir)
    :ok = Application.start(:tzdata)

    for id <- ["America/Winnipeg", "America/Rainy_River"],
        {instant, name, abbreviation, offset} <- [
          {~U[2027-01-01 00:00:00Z], "Central Standard Time", "CST", -21_600},
          {~U[2027-07-01 00:00:00Z], "Central Daylight Time", "CDT", -18_000}
        ] do
      assert {:ok, zone} = Zonex.get(id, instant)
      assert zone.generic_long_name == "Central Time"
      assert {zone.long_name, zone.abbreviation, zone.offset} == {name, abbreviation, offset}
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
    assert french.meta_zone.long.generic == "heure du Pacifique nord-américain"
    assert french.generic_long_name == "heure du Pacifique nord-américain (Colombie-Britannique)"
    assert french.long_name == french.generic_long_name
    assert french.abbreviation == "PCT"
    assert french.zone.abbreviation == "MST"
    Zonex.Cldr.put_locale(:fr)
    assert french == Zonex.get_canonical!("Canada/Pacific", instant)
    assert zone == Zonex.get_canonical!("Canada/Pacific", instant, locale: :en)
  end

  test "uses local punctuation and names starting at the transition" do
    instant = ~U[2026-11-01 09:00:00Z]
    before = Zonex.get_canonical!("America/Vancouver", DateTime.add(instant, -1), locale: :zh)
    assert before.generic_long_name == "北美太平洋时间"
    assert before.abbreviation == "PDT"
    zone = Zonex.get_canonical!("America/Vancouver", instant, locale: :zh)
    assert zone.generic_long_name == "北美太平洋时间（不列颠哥伦比亚）"
    assert zone.abbreviation == "PCT"
    assert zone in Zonex.list_canonical(instant, locale: :zh)
    assert {:ok, ^zone} = Zonex.get_canonical("Canada/Pacific", instant, locale: :zh)
    japanese = Zonex.get_canonical!("America/Vancouver", instant, locale: :ja)
    assert japanese.generic_long_name == "ブリティッシュコロンビア州時間"
  end

  test "uses localized cities and offsets when metazone translations are unavailable" do
    instant = ~U[2027-01-01 00:00:00Z]
    assert Zonex.get_canonical!("Asia/Urumqi", instant, locale: :ja).long_name == "ウルムチ時間"

    assert Zonex.get_canonical!("Etc/GMT+5", instant, locale: :ar).generic_long_name ==
             "غرينتش-05:00"

    west = Zonex.get_canonical!("Etc/GMT+5", instant, locale: :fr)
    assert west.generic_long_name == "UTC−05:00"
    assert west.formatted_offset == "-05:00"
    assert Zonex.get_canonical!("Etc/GMT-5", instant, locale: :fr).long_name == "UTC+05:00"
  end

  test "accepts a locale option" do
    %{meta_zone: meta_zone} =
      Zonex.get_canonical!("America/Chicago", ~U[2022-01-01 00:00:00Z], locale: :fr)

    assert %{
             long: %{generic: "heure du centre nord-américain"}
           } = meta_zone
  end

  test "canonical offsets include the signed seasonal adjustment" do
    for %{zone: period, offset: offset} <- all_canonical() do
      assert %Zonex.Period{} = period
      assert offset == period.utc_offset + period.std_offset
    end

    winter = Zonex.get_canonical!("Europe/Dublin", ~U[2027-01-01 00:00:00Z])
    assert %Zonex.Period{utc_offset: 3600, std_offset: -3600} = winter.zone
    assert winter.offset == 0
  end

  test "periods use inclusive UTC starts and exclusive UTC ends" do
    start = ~U[2027-03-14 10:00:00Z]
    prior = Zonex.get_canonical!("America/Los_Angeles", DateTime.add(start, -1))
    assert prior.zone.until == start

    assert %Zonex.Period{
             abbreviation: "PDT",
             utc_offset: -28_800,
             std_offset: 3600,
             from: ^start,
             until: ~U[2027-11-07 09:00:00Z]
           } = Zonex.get_canonical!("America/Los_Angeles", start).zone

    assert %Zonex.Period{from: :min, until: :max, abbreviation: "GMT"} =
             Zonex.get_canonical!("Etc/GMT", start).zone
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

    kathmandu = DateTime.shift_zone!(during_fallback, "Asia/Kathmandu", Tzdata.TimeZoneDatabase)
    zone = Zonex.get_canonical!(name, kathmandu)
    assert zone.dst
    assert zone.formatted_offset == "+02:00"
    assert zone in Zonex.list_canonical(kathmandu)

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

  defp preference_batches(groups) do
    for group <- groups, {member, index} <- Enum.with_index(group.members), index > 0 do
      {index, member.name}
    end
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.values()
  end

  defp assert_search_round_trips(groups) do
    pairs = Enum.map(groups, &{&1.representative.generic_long_name, &1.representative.offset})
    assert pairs -- Enum.uniq(pairs) == []

    for group <- groups, member <- group.members do
      if city = member.exemplar_city do
        target = Zonex.search_target(group, city)
        assert target.exemplar_city == city
        assert target.canonical_name == member.canonical_name
        assert target.name in group.search_member_ids[city]
        assert member != group.representative or target == member
      end

      term = member.generic_long_name
      target = Zonex.search_target(group, term) || group.representative

      # Tijuana and its aliases display the broad Pacific label shared with Los Angeles.
      if member.canonical_name == "America/Tijuana" and term == member.meta_zone.long.generic do
        assert target == group.representative
      else
        assert target.generic_long_name == term, "#{member.name}: #{term} selected #{target.name}"
        assert target.name in group.search_member_ids[term]
        assert member != group.representative or target == member
      end
    end
  end

  # Start from IANA links, not the picker: a missing alias must fail the audit.
  # Australia also has legacy state and shorthand links without cities.
  defp geographic_aliases(instant) do
    for {id, _} <- Tzdata.links(),
        [area, _] <- [String.split(id, "/", parts: 2)],
        area in ~w(Africa America Antarctica Arctic Asia Atlantic Australia Europe Indian Pacific),
        {:ok, place} = Zonex.get(id, instant, locale: :en),
        area != "Australia" or not is_nil(place.exemplar_city),
        into: %{},
        do: {id, place}
  end

  # These places have a regional choice separate from the source of their clock.
  # Identify it by a canonical member, independent of labels and default ranking.
  defp regional_group(groups, place) do
    anchor =
      case place.name do
        "America/Yellowknife" -> "America/Inuvik"
        "Asia/Kuala_Lumpur" -> "Asia/Kuching"
        "Pacific/Majuro" -> "Pacific/Kwajalein"
        _ -> place.canonical_name
      end

    Enum.find(groups, fn group -> Enum.any?(group.members, &(&1.name == anchor)) end)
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
