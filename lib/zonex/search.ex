defmodule Zonex.Search do
  @moduledoc false

  def group(members, year, locale) do
    entries =
      for zone <- members,
          term <- Enum.uniq(current_terms(zone) ++ seasonal_terms(zone, year, locale)),
          is_binary(term) and term != "" and not String.contains?(term, "/"),
          do: {term, zone.name}

    %{
      representative: hd(members),
      members: members,
      search_terms: entries |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
      search_member_ids: Enum.group_by(entries, &elem(&1, 0), &elem(&1, 1))
    }
  end

  defp current_terms(zone) do
    # A regional override can supersede the metazone's seasonal abbreviation.
    short =
      case zone.meta_zone do
        %{long: %{current: name}, short: %{current: abbr}} when name == zone.long_name -> abbr
        _ -> nil
      end

    [zone.exemplar_city, zone.generic_long_name, zone.long_name, zone.abbreviation, short]
  end

  # CLDR can share daylight names with fixed clocks. Read the actual neighboring
  # season so IANA abbreviations and regional overrides also work without CLDR shorts.
  defp seasonal_terms(%{zone: %{until: :max}}, _, _), do: []

  defp seasonal_terms(zone, year, locale) do
    period = zone.zone
    previous = if period.from != :min, do: DateTime.add(period.from, -1)

    Enum.find_value([period.until, previous], [], fn
      %DateTime{year: ^year} = at ->
        {:ok, other} = Zonex.get(zone.name, at, locale: locale)

        if other.dst != zone.dst and other.offset != zone.offset and
             other.generic_long_name == zone.generic_long_name do
          generic_terms(zone) ++ current_terms(other)
        end

      _ ->
        nil
    end)
  end

  defp generic_terms(%{meta_zone: %{long: %{current: name}} = meta, long_name: name}) do
    [meta.long.generic, meta.short && meta.short.generic]
  end

  defp generic_terms(_), do: []
end
