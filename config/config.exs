import Config

config :zonex, cldr_backend: Zonex.Cldr

# Keep the checked-in snapshot immutable and tests independent of network updates.
config :tzdata, data_dir: Path.expand("../priv/tzdata", __DIR__), autoupdate: :disabled
