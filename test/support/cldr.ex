defmodule Zonex.Cldr do
  @moduledoc """
  A CLDR backend for tests.
  """

  require Cldr.TimeZoneName
  require Zonex.Localization

  use Cldr,
    default_locale: "en",
    locales: ["en", "fr", "es", "de", "ja", "zh", "ar", "pt", "nl", "da"],
    providers: [Cldr.TimeZoneName, Zonex.Localization]
end
