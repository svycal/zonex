defmodule Zonex.Representatives do
  @moduledoc false

  alias Zonex.DisplayNames
  alias Zonex.ExemplarCities
  alias Zonex.MetaZones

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

  # Rank before localization so the compact picker only builds one zone per group.
  def groups(ids, aliases, instant, opts) do
    finish = window_end(instant, Keyword.fetch(opts, :until), ids)
    {seconds, _} = DateTime.to_gregorian_seconds(instant)
    ranks = opts |> Keyword.get(:preferred, []) |> Enum.uniq() |> Enum.with_index() |> Map.new()

    clocks =
      for id <- ids do
        [period] = Tzdata.periods_for_time(id, seconds, :utc)
        offset = period.utc_off + period.std_off
        changes = if finish, do: offset_changes(id, period.until.utc, offset, finish)
        {group, priority} = representative_group(id, instant, period)
        {{group, offset, changes}, {id, id, period, priority}}
      end

    clocks
    |> group_members(aliases, instant)
    |> Map.values()
    |> Enum.map(&rank_members(&1, ranks))
    |> Enum.sort_by(fn [{name, _, _} | _] -> name end)
  end

  defp group_members(clocks, aliases, instant) do
    canonical = Enum.group_by(clocks, &elem(&1, 0), &elem(&1, 1))

    for {key, {id, _, period, priority}} <- clocks,
        name <- Map.get(aliases, id, []),
        ExemplarCities.geographic_alias?(name),
        reduce: canonical do
      groups ->
        local = alias_key(name, id, instant, period, key)
        destination = if Map.has_key?(canonical, local), do: local, else: key
        Map.update!(groups, destination, &[{name, id, period, priority} | &1])
    end
  end

  # An alias can have its own CLDR metazone (Kuala Lumpur) or only a
  # regional rule (Yellowknife). Its schedule always comes from the target.
  defp alias_key(name, id, instant, period, {group, offset, changes}) do
    local =
      case MetaZones.resolve(MetaZones.rules_for_zone(name), instant) do
        {:ok, meta} -> meta
        {:error, :meta_zone_not_found} -> default_meta(group)
      end

    rule = DisplayNames.resolve(DisplayNames.rule_id(name, id), instant, period.until.utc, offset)
    {{local, rule[:group]}, offset, changes}
  end

  defp default_meta({meta, _}), do: meta
  defp default_meta(_), do: nil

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

  defp rank_members(members, ranks) do
    members
    |> Enum.sort_by(fn {name, id, _, priority} ->
      {Map.get(ranks, name, map_size(ranks)), name != id, priority, name}
    end)
    |> Enum.map(fn {name, id, period, _} -> {name, id, period} end)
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

  defp offset_changes(_, at, _, finish) when at == :max or at >= finish, do: []

  defp offset_changes(id, at, previous, finish) do
    [period] = Tzdata.periods_for_time(id, at, :utc)
    offset = period.utc_off + period.std_off
    rest = offset_changes(id, period.until.utc, offset, finish)
    if offset == previous, do: rest, else: [{at, offset} | rest]
  end
end
