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
    * `:offset` — where the page starts (0-based, default 0); the metadata's
      `next_offset` is the value for the next page, `nil` on the last one.
      Google's ranking shifts a little between requests, so a hotel may come
      on two pages: dedupe by `id` when joining them
    * `:req_options` — merged into the Req request (proxy, test plug)

  The query's optional `:hotel_classes` (stars, `2..5`) is Google's own
  "Hotel class" filter: the search returns only those, across all pages.

  It reads an undocumented page: when Google changes it, `get_hotels/2`
  returns `{:error, _}` instead of wrong data.
  """

  alias FetchHotel.{Client, Parser, ProtoEncoder}

  @type query :: %{
          required(:location) => String.t(),
          required(:check_in) => Date.t(),
          required(:check_out) => Date.t(),
          optional(:adults) => pos_integer(),
          optional(:hotel_classes) => [2..5]
        }

  # Google Hotels' own "next page" starts 18 results further on.
  @page_step 18

  @doc "Fetch the hotels for `query`. See the module doc for options."
  @spec get_hotels(query(), keyword()) ::
          {:ok, {FetchHotel.Metadata.t(), [FetchHotel.Hotel.t()]}} | {:error, term()}
  def get_hotels(
        %{location: location, check_in: %Date{} = check_in, check_out: %Date{} = check_out} =
          query,
        opts \\ []
      ) do
    classes = Map.get(query, :hotel_classes, [])
    offset = Keyword.get(opts, :offset, 0)

    cond do
      Date.compare(check_out, check_in) != :gt ->
        {:error, :invalid_dates}

      not (is_list(classes) and Enum.all?(classes, &(&1 in 2..5))) ->
        {:error, :invalid_hotel_classes}

      not (is_integer(offset) and offset >= 0) ->
        {:error, :invalid_offset}

      true ->
        language = Keyword.get(opts, :language, "en")
        ts = ProtoEncoder.encode_ts(check_in, check_out, Map.get(query, :adults, 1), classes)
        q = search_text(location, language)

        with {:ok, html} <-
               Client.fetch(
                 q,
                 ts,
                 language,
                 Keyword.get(opts, :currency, "USD"),
                 Keyword.get(opts, :country),
                 Keyword.get(opts, :req_options, []),
                 page_params(offset)
               ),
             {:ok, {meta, hotels}} <- Parser.parse(html) do
          {:ok,
           {%{
              meta
              | link: search_link(q, ts, language),
                offset: offset,
                next_offset: next_offset(offset, hotels)
            }, hotels}}
        end
    end
  end

  defp page_params(0), do: []
  defp page_params(offset), do: [qs: ProtoEncoder.encode_qs(offset)]

  # A page shorter than the step is the last one.
  defp next_offset(offset, hotels) when length(hotels) >= @page_step, do: offset + @page_step
  defp next_offset(_offset, _hotels), do: nil

  @doc "The free-text search sent to Google for `location` in `language`."
  @spec search_text(String.t(), String.t() | nil) :: String.t()
  def search_text(location, "pt" <> _), do: "hotéis em " <> location
  def search_text(location, _language), do: "hotels in " <> location

  defp search_link(q, ts, language),
    do: "https://www.google.com/travel/search?" <> URI.encode_query(q: q, ts: ts, hl: language)
end
