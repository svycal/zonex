defmodule Zonex.Aliases do
  @moduledoc """
  Helpers for time zone aliases.
  """

  import SweetXml

  # The first BCP 47 alias is the stable ID used in CLDR's metazone data.
  @timezone_file Path.expand("../../priv/timezone.xml", __DIR__)
  @external_resource @timezone_file
  @cldr_names @timezone_file
              |> File.read!()
              |> SweetXml.parse(fetch_fun: fn _, state -> {:ok, :not_fetched, state} end)
              |> xpath(~x"//key[@name='tz']/type[@iana]/@alias"sl)
              |> Enum.flat_map(fn names ->
                [stable | aliases] = String.split(names)
                Enum.map(aliases, &{&1, stable})
              end)
              |> Map.new()

  @doc false
  @spec cldr_name(Calendar.time_zone()) :: Calendar.time_zone()
  def cldr_name(name), do: Map.get(@cldr_names, name, name)

  @doc """
  A mapping of canonical zone names to aliases.

  This is the reverse of `Tzdata.links/0`.
  """
  @spec forward_mapping() :: %{Calendar.time_zone() => [Calendar.time_zone()]}
  def forward_mapping, do: index().aliases

  @doc false
  def index do
    version = Tzdata.tzdata_version()

    case :persistent_term.get({__MODULE__, :index}, nil) do
      {^version, index} -> index
      _ -> build_index(version)
    end
  end

  defp build_index(version) do
    canonical = Tzdata.canonical_zone_list()
    links = Tzdata.links()
    targets = Map.merge(Map.new(canonical, &{&1, &1}), links)

    aliases =
      links
      |> Enum.reject(fn {name, _} -> Zonex.legacy?(name) end)
      |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))

    index = %{canonical: canonical, targets: targets, aliases: aliases}
    :persistent_term.put({__MODULE__, :index}, {version, index})
    index
  end
end
