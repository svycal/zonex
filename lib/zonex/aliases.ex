defmodule Zonex.Aliases do
  @moduledoc """
  Helpers for time zone aliases.
  """

  import SweetXml

  # In CLDR's BCP 47 data the first alias is the stable CLDR ID. Only
  # explicit IANA renames apply here, not links between different cities.
  @timezone_file Path.expand("../../priv/timezone.xml", __DIR__)
  @external_resource @timezone_file
  @cldr_names @timezone_file
              |> File.read!()
              |> SweetXml.parse(fetch_fun: fn _, state -> {:ok, :not_fetched, state} end)
              |> xpath(~x"//key[@name='tz']/type[@iana]"el,
                iana: ~x"./@iana"s,
                names: ~x"./@alias"s
              )
              |> Map.new(fn entry -> {entry.iana, hd(String.split(entry.names))} end)

  @doc false
  @spec cldr_name(Calendar.time_zone()) :: Calendar.time_zone()
  def cldr_name(name), do: Map.get(@cldr_names, name, name)

  @doc """
  A mapping of canonical zone names to aliases.

  This is the reverse of `Tzdata.links/0`.
  """
  @spec forward_mapping() :: %{Calendar.time_zone() => [Calendar.time_zone()]}
  def forward_mapping do
    Tzdata.links()
    |> Enum.filter(&(!Zonex.legacy?(elem(&1, 0))))
    |> Enum.group_by(&elem(&1, 1))
    |> Enum.map(&{elem(&1, 0), Enum.map(elem(&1, 1), fn {value, _} -> value end)})
    |> Map.new()
  end
end
