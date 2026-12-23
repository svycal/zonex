defmodule Zonex.Localization do
  @moduledoc """
  CLDR provider for geographic qualifiers and localized time zone formats.
  """

  @regions %{
    "America/Vancouver" => :cabc,
    "America/Los_Angeles" => :US,
    "America/Edmonton" => :caab,
    "America/Yellowknife" => :cant,
    "America/Inuvik" => :cant,
    "America/Winnipeg" => :camb,
    "America/Rainy_River" => :caon,
    "America/Cayman" => :KY,
    "America/Phoenix" => :usaz,
    "America/Regina" => :cask,
    "America/Swift_Current" => :cask,
    "America/Bahia_Banderas" => :MX,
    "America/Chihuahua" => :MX,
    "America/Merida" => :MX,
    "America/Mexico_City" => :MX,
    "America/Monterrey" => :MX,
    "America/Belize" => :"013",
    "America/Costa_Rica" => :"013",
    "America/El_Salvador" => :"013",
    "America/Guatemala" => :"013",
    "America/Managua" => :"013",
    "America/Tegucigalpa" => :"013",
    "America/Jamaica" => :JM,
    "America/Panama" => :PA,
    "America/Barbados" => :"029",
    "America/Martinique" => :"029",
    "America/Puerto_Rico" => :"029",
    "America/Santo_Domingo" => :"029",
    "Australia/Brisbane" => :auqld,
    "Australia/Lindeman" => :auqld,
    "Australia/Darwin" => :aunt,
    "Africa/Cairo" => :EG,
    "Asia/Beirut" => :LB,
    "Asia/Gaza" => :PS,
    "Asia/Hebron" => :PS,
    "Africa/Algiers" => :DZ,
    "Africa/Tunis" => :TN,
    "Africa/Tripoli" => :LY,
    "Africa/Casablanca" => :MA,
    "Africa/El_Aaiun" => :EH
  }

  @doc false
  def cldr_backend_provider(config) do
    quote bind_quoted: [config: Macro.escape(config), codes: Macro.escape(@regions)] do
      for locale <- Cldr.Locale.Loader.known_locale_names(config) do
        data = Cldr.Locale.Loader.get_locale(locale, config)
        patterns = data.dates.time_zone_names

        regions =
          Map.new(codes, fn {id, code} ->
            {id,
             get_in(data, [:territories, code, :standard]) || get_in(data, [:subdivisions, code])}
          end)

        formats = %{
          regions: regions,
          fallback: patterns.fallback_format,
          region: patterns.region_format.generic,
          gmt: patterns.gmt_format,
          hours: String.split(patterns.hour_format, ";"),
          zero: patterns.gmt_zero_format
        }

        def zonex_formats(unquote(locale)), do: unquote(Macro.escape(formats))
      end
    end
  end

  @doc false
  def formats(backend, locale) do
    if function_exported?(backend, :zonex_formats, 1) do
      backend.zonex_formats(locale)
    else
      %{
        regions: %{},
        fallback: [1, " (", 0, ")"],
        region: [0],
        gmt: ["UTC", 0],
        hours: ["+HH:mm", "-HH:mm"],
        zero: "UTC"
      }
    end
  end

  @doc false
  def qualify(zone, id, locale, formats) do
    place = formats.regions[id] || zone.exemplar_city || zone.meta_zone.exemplar_city

    if region_only?(zone.meta_zone.name, locale, id) do
      format(formats.region, [place])
    else
      format(formats.fallback, [place, zone.generic_long_name])
    end
  end

  # Japanese CLDR names for these metazones explicitly say “United States”.
  defp region_only?("America_" <> _, %{language: "ja"}, id), do: id != "America/Los_Angeles"

  defp region_only?(metazone, _, id) do
    metazone in ["British", "Irish", "GMT", "Europe_Western", "Europe_Central"] or
      id in ["Africa/Tripoli", "Europe/Kaliningrad"]
  end

  @doc false
  def fallback(zone, city, formats) do
    label =
      cond do
        city -> format(formats.region, [city])
        zone.offset == 0 -> formats.zero
        true -> format(formats.gmt, [local_offset(zone.formatted_offset, formats.hours)])
      end

    %{zone | generic_long_name: label, long_name: label, exemplar_city: city}
  end

  defp local_offset(<<sign, hour::binary-size(2), ?:, minute::binary>>, [positive, negative]) do
    pattern = if sign == ?-, do: negative, else: positive

    pattern
    |> String.replace("HH", hour)
    |> String.replace("H", Integer.to_string(String.to_integer(hour)))
    |> String.replace("mm", minute)
  end

  defp format(pattern, values) do
    Enum.map_join(pattern, fn
      index when is_integer(index) -> Enum.fetch!(values, index)
      text -> text
    end)
  end
end
