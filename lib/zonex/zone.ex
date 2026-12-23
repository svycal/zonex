defmodule Zonex.Zone do
  @moduledoc """
  An aggregated time zone.

  `zone` holds the `Zonex.Period` for `canonical_name` at the requested instant.
  """

  alias Zonex.MetaZones.MetaZone
  alias Zonex.WindowsZones.WindowsZone

  @enforce_keys [
    :name,
    :meta_zone,
    :windows_zone,
    :long_name,
    :generic_long_name,
    :exemplar_city,
    :aliases,
    :zone,
    :offset,
    :formatted_offset,
    :abbreviation,
    :golden,
    :legacy,
    :dst,
    :canonical
  ]
  defstruct @enforce_keys ++ [canonical_name: nil]

  @type t :: %__MODULE__{
          name: Calendar.time_zone(),
          canonical_name: Calendar.time_zone() | nil,
          meta_zone: MetaZone.t() | nil,
          windows_zone: WindowsZone.t() | nil,
          long_name: String.t(),
          generic_long_name: String.t(),
          exemplar_city: String.t() | nil,
          aliases: [Calendar.time_zone()],
          zone: Zonex.Period.t(),
          offset: integer(),
          formatted_offset: String.t(),
          abbreviation: String.t(),
          golden: boolean(),
          legacy: boolean(),
          dst: boolean(),
          canonical: boolean()
        }
end
