defmodule FetchHotel do
  @moduledoc """
  Scrapes Google Hotels and returns structured hotel data — no API key
  required. Sibling of `FetchFlight`, same shape: a query, one HTTP request,
  `{:ok, {metadata, results}}`.

      query = %{
        location: "Garanhuns PE",
        check_in: ~D[2026-12-15],
        check_out: ~D[2026-12-16],
        adults: 2
      }

      {:ok, {metadata, hotels}} =
        FetchHotel.get_hotels(query, language: "pt-BR", currency: "BRL", country: "BR")

  `location` is free text (city, neighbourhood, landmark), sent as the search
  Google would get from its own search box. Each `FetchHotel.Hotel` carries the
  lowest nightly price shown (`nil` when no booking site lists the property),
  rating, reviews, class, coordinates, website and the Google Hotels link.

  ## Options

    * `:language` — `hl`, default `"en"`; `"pt-BR"` searches "hotéis em …"
    * `:currency` — `curr`, default `"USD"`
    * `:country` — `gl`, the point of sale (see `FetchHotel.Client.fetch/6`)
    * `:req_options` — merged into the Req request (proxy, test plug)

  It reads an undocumented page: when Google changes it, `get_hotels/2`
  returns `{:error, _}` instead of wrong data.
  """

  alias FetchHotel.{Client, Parser, ProtoEncoder}

  @type query :: %{
          required(:location) => String.t(),
          required(:check_in) => Date.t(),
          required(:check_out) => Date.t(),
          optional(:adults) => pos_integer()
        }

  @doc "Fetch the hotels for `query`. See the module doc for options."
  @spec get_hotels(query(), keyword()) ::
          {:ok, {FetchHotel.Metadata.t(), [FetchHotel.Hotel.t()]}} | {:error, term()}
  def get_hotels(
        %{location: location, check_in: %Date{} = check_in, check_out: %Date{} = check_out} =
          query,
        opts \\ []
      ) do
    if Date.compare(check_out, check_in) == :gt do
      language = Keyword.get(opts, :language, "en")
      ts = ProtoEncoder.encode_ts(check_in, check_out, Map.get(query, :adults, 1))
      q = search_text(location, language)

      with {:ok, html} <-
             Client.fetch(
               q,
               ts,
               language,
               Keyword.get(opts, :currency, "USD"),
               Keyword.get(opts, :country),
               Keyword.get(opts, :req_options, [])
             ),
           {:ok, {meta, hotels}} <- Parser.parse(html) do
        {:ok, {%{meta | link: search_link(q, ts, language)}, hotels}}
      end
    else
      {:error, :invalid_dates}
    end
  end

  @doc "The free-text search sent to Google for `location` in `language`."
  @spec search_text(String.t(), String.t() | nil) :: String.t()
  def search_text(location, "pt" <> _), do: "hotéis em " <> location
  def search_text(location, _language), do: "hotels in " <> location

  defp search_link(q, ts, language),
    do: "https://www.google.com/travel/search?" <> URI.encode_query(q: q, ts: ts, hl: language)
end
