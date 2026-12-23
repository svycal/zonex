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

    ids
    |> Enum.map(fn id ->
      [period] = Tzdata.periods_for_time(id, seconds, :utc)
      {group, priority} = representative_group(id, instant, period)
      {{group, period.utc_off + period.std_off}, {id, period, priority}}
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.flat_map(fn {{_, offset}, clocks} -> split_clocks(clocks, offset, finish) end)
    |> Enum.map(&rank_members(&1, aliases, ranks))
    |> Enum.sort_by(fn [{name, _, _} | _] -> name end)
  end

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

  defp rank_members(clocks, aliases, ranks) do
    clocks
    |> Enum.flat_map(fn {id, period, priority} ->
      places = Enum.filter(Map.get(aliases, id, []), &ExemplarCities.geographic_alias?/1)
      Enum.map([id | places], &{&1, id, period, priority})
    end)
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

  defp split_clocks(clocks, _, nil), do: [clocks]
  defp split_clocks([_] = clocks, _, _), do: [clocks]

  defp split_clocks(clocks, offset, finish) do
    clocks
    |> Enum.group_by(fn {id, period, _} ->
      offset_changes(id, period.until.utc, offset, finish)
    end)
    |> Map.values()
  end

  defp offset_changes(_, at, _, finish) when at == :max or at >= finish, do: []

  defp offset_changes(id, at, previous, finish) do
    [period] = Tzdata.periods_for_time(id, at, :utc)
    offset = period.utc_off + period.std_off
    rest = offset_changes(id, period.until.utc, offset, finish)
    if offset == previous, do: rest, else: [{at, offset} | rest]
  end
end
