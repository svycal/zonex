defmodule Zonex.MetaZones do
  @moduledoc """
  Meta zone data.
  """

  use GenServer
  import SweetXml
  alias Zonex.MetaZones.Rule

  @type meta_zone_name :: String.t()
  @type territory :: String.t()

  @fallback_metazones %{
    "Etc/UTC" => "GMT",
    "CST6CDT" => "America_Central",
    "EST5EDT" => "America_Eastern",
    "MST7MDT" => "America_Mountain",
    "PST8PDT" => "America_Pacific"
  }

  @doc """
  Lists the rules for a given time zone.
  """
  @spec rules_for_zone(zone_name :: Calendar.time_zone()) :: [Rule.t()]
  def rules_for_zone(zone_name) do
    rules()[Zonex.Aliases.cldr_name(zone_name)] || fallback_rules(zone_name)
  end

  defp fallback_rules(zone_name) do
    case @fallback_metazones[zone_name] do
      nil -> []
      name -> [%Rule{from: beginning_of_time(), to: end_of_time(), mzone: name}]
    end
  end

  @doc """
  Resolves the correct meta zone name at a particular instant.
  """
  @spec resolve(rules :: [Rule.t()], instant :: DateTime.t()) ::
          {:ok, meta_zone_name()} | {:error, term()}
  def resolve([_ | _] = rules, %DateTime{} = instant) do
    rules
    |> Enum.find(&between?(&1, instant))
    |> then(fn
      %Rule{mzone: mzone} -> {:ok, mzone}
      _ -> {:error, :meta_zone_not_found}
    end)
  end

  def resolve(_, _), do: {:error, :meta_zone_not_found}

  @doc """
  Gets the territories for a time zone (and its current meta zone).
  """
  @spec territories(zone_name :: Calendar.time_zone(), mzone :: meta_zone_name()) :: [territory()]
  def territories(zone_name, mzone) do
    values = territories_map()[Zonex.Aliases.cldr_name(zone_name)] || []

    Enum.reduce(values, [], fn value, acc ->
      if value.mzone == mzone do
        [value.territory | acc]
      else
        acc
      end
    end)
  end

  # Client

  @doc """
  Starts the process.
  """
  def start_link([]) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  # Server

  # The parsed data lives in `:persistent_term` so lookups read it without
  # copying. The process owns parsing at startup.
  @impl GenServer
  def init(_arg) do
    path = Application.app_dir(:zonex, "priv/metaZones.xml")
    contents = File.read!(path)
    :persistent_term.put({__MODULE__, :rules}, parse_rules(contents))
    :persistent_term.put({__MODULE__, :territories}, parse_territories(contents))
    {:ok, nil}
  end

  # Private helpers

  defp rules do
    :persistent_term.get({__MODULE__, :rules})
  end

  defp territories_map do
    :persistent_term.get({__MODULE__, :territories})
  end

  defp parse_rules(xml) do
    xml
    |> parse_xml()
    |> xpath(~x"//supplementalData/metaZones/metazoneInfo/timezone"el,
      name: ~x"./@type"s,
      rules: [
        ~x"./usesMetazone"l,
        mzone: ~x"./@mzone"s,
        from: ~x"./@from"s |> transform_by(&parse_date/1),
        to: ~x"./@to"s |> transform_by(&parse_date/1)
      ]
    )
    |> Enum.map(&{&1[:name], parse_rule_list(&1[:rules])})
    |> Map.new()
  end

  defp parse_territories(xml) do
    xml
    |> parse_xml()
    |> xpath(~x"//supplementalData/metaZones/mapTimezones/mapZone"el,
      zone_name: ~x"./@type"s,
      territory: ~x"./@territory"s,
      mzone: ~x"./@other"s
    )
    |> Enum.reduce(%{}, fn %{zone_name: zone_name, territory: territory, mzone: mzone}, acc ->
      territories = Map.get(acc, zone_name, [])
      Map.put(acc, zone_name, [%{mzone: mzone, territory: territory} | territories])
    end)
  end

  defp parse_xml(xml) do
    # CLDR documents carry a SYSTEM DOCTYPE; skip DTD fetching (xmerl would
    # otherwise try to read the .dtd off disk and crash with :enoent).
    SweetXml.parse(xml, fetch_fun: fn _uri, state -> {:ok, :not_fetched, state} end)
  end

  defp parse_date(""), do: nil
  defp parse_date(<<minute::binary-size(16)>>), do: parse_date(minute <> ":00")

  defp parse_date(value) when is_binary(value) do
    {:ok, datetime, 0} = DateTime.from_iso8601(value <> "Z")
    datetime
  end

  defp parse_date(_), do: nil

  defp parse_rule_list(data) do
    Enum.map(data, &parse_rule/1)
  end

  defp parse_rule(data) do
    %Rule{
      from: data[:from] || beginning_of_time(),
      to: data[:to] || end_of_time(),
      mzone: data[:mzone]
    }
  end

  defp beginning_of_time do
    ~U[0000-01-01 00:00:00Z]
  end

  defp end_of_time do
    ~U[9999-01-01 00:00:00Z]
  end

  defp between?(rule, instant) do
    DateTime.compare(instant, rule.from) in [:gt, :eq] and
      DateTime.compare(instant, rule.to) in [:lt]
  end
end
