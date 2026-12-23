defmodule Zonex.Period do
  @moduledoc """
  The IANA clock rules in effect at the requested instant.

  `from` is inclusive and `until` is exclusive. Both are UTC `DateTime`s,
  with `:min` and `:max` for unbounded intervals. Offsets are in seconds.
  Add `utc_offset` and `std_offset` to get the total offset. The seasonal
  adjustment `std_offset` can be negative.

  `abbreviation` comes from Tzdata. Use `Zonex.Zone.abbreviation` for display.
  """

  @enforce_keys [:abbreviation, :utc_offset, :std_offset, :from, :until]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          abbreviation: String.t(),
          utc_offset: integer(),
          std_offset: integer(),
          from: DateTime.t() | :min,
          until: DateTime.t() | :max
        }

  @doc false
  def from_tzdata(period) do
    %__MODULE__{
      abbreviation: period.zone_abbr,
      utc_offset: period.utc_off,
      std_offset: period.std_off,
      from: boundary(period.from.utc),
      until: boundary(period.until.utc)
    }
  end

  defp boundary(limit) when limit in [:min, :max], do: limit
  defp boundary(seconds), do: DateTime.from_gregorian_seconds(seconds)
end
