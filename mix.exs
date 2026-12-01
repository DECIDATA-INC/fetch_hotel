defmodule FetchHotel.MixProject do
  use Mix.Project

  @version "0.2.0"
  @source_url "https://github.com/DECIDATA-INC/fetch_hotel"

  def project do
    [
      app: :fetch_hotel,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      description: description(),
      package: package(),
      deps: deps(),
      name: "FetchHotel",
      source_url: @source_url,
      docs: [
        main: "FetchHotel",
        source_ref: "v#{@version}",
        extras: ["README.md", "LICENSE"]
      ]
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp description do
    "Google Hotels scraper — encodes the stay as protobuf, fetches the results page, " <>
      "and returns structured hotel data. No API key required."
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url}
    ]
  end

  defp deps do
    [
      {:req, "~> 0.5"},
      {:jason, "~> 1.4"},
      # Req.Test plugs in the tests.
      {:plug, "~> 1.16", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
