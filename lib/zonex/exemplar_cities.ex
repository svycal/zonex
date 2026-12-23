defmodule Zonex.ExemplarCities do
  @moduledoc false

  alias Zonex.MetaZones

  # CLDR shares a metazone lookup ID across these distinct locations.
  @overrides %{
    "America/Argentina/ComodRivadavia" => "Comodoro Rivadavia",
    "America/Coral_Harbour" => "Coral Harbour",
    "America/Fort_Wayne" => "Fort Wayne",
    "America/Rosario" => "Rosario",
    "Australia/Canberra" => "Canberra",
    "Australia/Currie" => "Currie",
    "Europe/Uzhgorod" => "Uzhgorod",
    "Europe/Zaporozhye" => "Zaporozhye",
    "Pacific/Yap" => "Yap"
  }

  @fallbacks %{"Antarctica/Palmer" => "Palmer Land", "Asia/Urumqi" => "Ürümqi"}

  def resolve(name, _, _) when is_map_key(@overrides, name), do: @overrides[name]
  def resolve(_, _, %{exemplar_city: city}), do: city
  def resolve(name, name, nil), do: @fallbacks[name] || default(name)

  def resolve(name, _, nil) do
    if geographic_alias?(name), do: default(name)
  end

  def geographic_alias?(name) do
    [area | _] = String.split(name, "/", parts: 2)

    Map.has_key?(@overrides, name) or
      area in ~w(Africa America Antarctica Arctic Asia Atlantic Europe Indian Pacific)
  end

  # CLDR omits city names that can be derived from the last part of the ID.
  def default("Etc/" <> _), do: nil

  def default(name) do
    if not Zonex.legacy?(name), do: name |> Path.basename() |> String.replace("_", " ")
  end

  def fallback_display_name(%{canonical: true, meta_zone: nil, name: id} = zone)
      when not is_map_key(@fallbacks, id) do
    if MetaZones.rules_for_zone(id) == [], do: city_label(zone), else: zone
  end

  def fallback_display_name(zone), do: city_label(zone)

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
end
