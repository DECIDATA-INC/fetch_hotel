defmodule FetchHotel.Client do
  @moduledoc "HTTP for the Google Hotels results page."

  @url "https://www.google.com/travel/search"

  @headers [
    {"User-Agent",
     "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/121.0.0.0 Safari/537.36"},
    {"Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"}
  ]

  # Do not set Accept-Encoding by hand: Req negotiates compression itself and,
  # since 0.6, leaves the body compressed when the caller sets that header.

  @doc """
  Fetch the results page for the free-text search `q` (e.g. `"hotéis em
  Garanhuns PE"`) and the stay encoded in `ts` (`FetchHotel.ProtoEncoder`).

  `country` (ISO 3166-1 alpha-2) is sent as `gl`, the point of sale: without
  it Google guesses the country from the caller's IP, and a server abroad gets
  another market's prices converted to `currency` (same reason as in
  `FetchFlight.Client`).

  `req_options` are merged into the request (proxy, `plug: {Req.Test, ...}`);
  `extra_params` go along with the query (the page's `qs`).

  Returns `{:ok, html_body}` or `{:error, reason}`.
  """
  def fetch(
        q,
        ts,
        language \\ "en",
        currency \\ "USD",
        country \\ nil,
        req_options \\ [],
        extra_params \\ []
      ) do
    options =
      [
        params: request_params(q, ts, language, currency, country) ++ extra_params,
        headers: request_headers(language)
      ]
      |> Keyword.merge(req_options)

    case Req.get(@url, options) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status}} -> {:error, {:http_status, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc false
  def request_params(q, ts, language, currency, country) do
    params = [q: q, ts: ts, hl: language, curr: currency]
    if country in [nil, ""], do: params, else: params ++ [gl: country]
  end

  @doc false
  # Accept-Language follows `hl`, so the page and the point of sale agree.
  def request_headers(language), do: @headers ++ [{"Accept-Language", accept_language(language)}]

  defp accept_language(language) when language in [nil, "", "en", "en-US"], do: "en-US,en;q=0.9"

  defp accept_language(language) do
    [primary | _] = String.split(language, "-")
    "#{language},#{primary};q=0.9"
  end
end
