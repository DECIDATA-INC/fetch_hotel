# FetchHotel

Google Hotels scraper for Elixir — sibling of [`fetch_flight`](https://github.com/DECIDATA-INC/fetch_flight). Encodes the stay (guests and dates) as a protobuf binary, fetches the Google Hotels results page and returns structured hotel data. **No API key, no account, no headless browser.**

```elixir
{:ok, {metadata, hotels}} =
  FetchHotel.get_hotels(
    %{location: "Garanhuns PE", check_in: ~D[2026-12-15], check_out: ~D[2026-12-16]},
    language: "pt-BR", currency: "BRL", country: "BR"
  )

Enum.find(hotels, &(&1.name == "Garanhuns Palace Hotel"))
#=> %FetchHotel.Hotel{
#     name: "Garanhuns Palace Hotel",
#     price: %FetchHotel.Price{amount: 353, display: "R$ 353", currency: "BRL", ...},
#     rating: 4.3, reviews: 1289, hotel_class: 5, ...
#   }
```

Made for quoting lodging all over Brazil, including small towns that hotel APIs don't cover well. The search takes a **city name as free text** — no mapping from city to a provider code.

---

## Contents

- [Why scraping, and why Google Hotels](#why-scraping-and-why-google-hotels)
- [Installation](#installation)
- [Usage](#usage)
- [Query and options](#query-and-options)
- [Result](#result)
- [Errors](#errors)
- [Coverage](#coverage)
- [Rate limiting](#rate-limiting)
- [How it works](#how-it-works)
- [Tests and fixtures](#tests-and-fixtures)
- [When Google changes the page](#when-google-changes-the-page)
- [Limitations](#limitations)
- [Versioning](#versioning)
- [License](#license)

---

## Why scraping, and why Google Hotels

Evaluated in December 2026 for quoting hotels in Brazilian towns:

| Option | Outcome |
|--------|---------|
| Booking.com Demand API, Expedia Rapid, RateHawk | Require a signed affiliate/partner contract |
| Amadeus Self-Service | Shut down in July 2026 (Enterprise contract only) |
| Nuitée / LiteAPI | Rate search is free only within a 5000:1 search-to-book ratio — quote-only use (no bookings) may be billed |
| SerpApi Google Hotels | Works; 250 searches/month free, then paid |
| Xotelo (TripAdvisor data) | Free and good coverage, but needs the TripAdvisor city code; search by name moved to paid RapidAPI |
| **Google Hotels (this library)** | Free, search by city name, ~1–1.5 s per search, lists guesthouses in towns no API covers |

The price is the **public** nightly price that booking sites show — a reference for a quote, not a negotiated rate.

## Installation

```elixir
def deps do
  [
    {:fetch_hotel, github: "DECIDATA-INC/fetch_hotel", tag: "v0.3.0"}
  ]
end
```

Requires Elixir `~> 1.17`. Runtime dependencies: `req` and `jason`.

## Usage

```elixir
query = %{
  location: "Garanhuns PE",   # free text: city (+ state), neighbourhood, landmark
  check_in: ~D[2026-12-15],
  check_out: ~D[2026-12-16],
  adults: 2                   # optional, default 1
}

case FetchHotel.get_hotels(query, language: "pt-BR", currency: "BRL", country: "BR") do
  {:ok, {metadata, hotels}} ->
    with_price = Enum.filter(hotels, & &1.price)
    IO.puts("#{length(hotels)} properties, #{length(with_price)} with a price")
    IO.puts("Same search on Google: #{metadata.link}")

  {:error, reason} ->
    # fall back to manual entry
    {:error, reason}
end
```

Adding the state to the city ("Itabaiana SE", not "Itabaiana") avoids towns with the same name in other states.

## Query and options

### Query

| Field | Type | Required | Notes |
|-------|------|----------|-------|
| `:location` | `String.t()` | yes | Sent as "hotéis em …" (Portuguese) or "hotels in …" (any other language) |
| `:check_in` | `Date.t()` | yes | |
| `:check_out` | `Date.t()` | yes | Must be after `check_in`, otherwise `{:error, :invalid_dates}` without any request |
| `:adults` | `pos_integer()` | no | Default `1`. Prices are per night for the room Google matches to the party |
| `:hotel_classes` | `[2..5]` | no | Google's own "Hotel class" filter (stars): only those come back, on every page. Outside `2..5`: `{:error, :invalid_hotel_classes}` without any request |

### Options

| Option | Default | Description |
|--------|---------|-------------|
| `:language` | `"en"` | BCP 47 tag, sent as `hl` and `Accept-Language`; also picks the search wording |
| `:currency` | `"USD"` | ISO 4217 code, sent as `curr` |
| `:country` | `nil` | ISO 3166-1 alpha-2 point of sale, sent as `gl`. Without it Google infers the market from the caller's IP, so a server abroad gets another market's prices converted to `:currency` |
| `:offset` | `0` | Where the page starts (0-based). Pass the previous page's `next_offset` to get the next one. Negative: `{:error, :invalid_offset}` |
| `:req_options` | `[]` | Merged into the Req request: a proxy (`connect_options`), retries, `plug: {Req.Test, ...}` in tests |

## Result

`{:ok, {%FetchHotel.Metadata{}, [%FetchHotel.Hotel{}]}}`, hotels in the order Google shows them (about 20 per page).

### Pages

```elixir
{:ok, {%{next_offset: next}, first}} = FetchHotel.get_hotels(query, opts)
{:ok, {_meta, second}} = FetchHotel.get_hotels(query, [offset: next] ++ opts)
```

`next_offset` is `nil` when the page was the last one. Google's ranking shifts a little between requests, so a hotel may come on two pages: dedupe by `id` when joining them. Each page is one request; see [Rate limiting](#rate-limiting) before walking many.

### `FetchHotel.Hotel`

| Field | Type | Example | Notes |
|-------|------|---------|-------|
| `id` | `String.t() \| nil` | `"ChgI27iyvvCT_uzDARoL..."` | Google Hotels property token |
| `name` | `String.t()` | `"Garanhuns Palace Hotel"` | Always present |
| `price` | `FetchHotel.Price.t() \| nil` | see below | `nil` when no booking site lists the property |
| `rating` | `float() \| nil` | `4.3` | Out of 5 |
| `reviews` | `integer() \| nil` | `1289` | |
| `hotel_class` | `1..5 \| nil` | `5` | Stars |
| `hotel_class_label` | `String.t() \| nil` | `"Hotel 5 estrelas"` | In the search language |
| `latitude`, `longitude` | `float() \| nil` | `-8.8847`, `-36.4819` | |
| `website` | `String.t() \| nil` | `"https://www.garanhunspalace.com.br/"` | The hotel's own site, when Google has it |
| `photo` | `String.t() \| nil` | `"https://lh3.googleusercontent.com/..."` | First photo of the property (present on every record seen so far) |
| `link` | `String.t() \| nil` | `"https://www.google.com/travel/hotels/entity/..."` | Property page on Google Hotels |

### `FetchHotel.Price`

| Field | Example | Notes |
|-------|---------|-------|
| `amount` | `353` | Rounded nightly price, as displayed |
| `exact` | `352.9` | Unrounded value from the same record |
| `display` | `"R$ 353"` | Formatted text (non-breaking spaces normalized) |
| `currency` | `"BRL"` | |
| `source` | `%FetchHotel.Source{name: "Booking.com", logo: "https://www.gstatic.com/travel-hotels/branding/..."}` | The booking site behind the price, when the record names it; `nil` for prices Google aggregates without naming a site |

### `FetchHotel.Source`

| Field | Example |
|-------|---------|
| `name` | `"Booking.com"` |
| `logo` | `"https://www.gstatic.com/travel-hotels/branding/61aadbe1-....png"` (absolute URL) |

In the Garanhuns fixture, 5 of the 13 priced properties name their source (mostly vacation rentals); hotel prices Google aggregates come without one.

### `FetchHotel.Metadata`

| Field | Notes |
|-------|-------|
| `check_in`, `check_out` | The stay as the page reports it — check it against the query |
| `currency` | |
| `link` | The same search on Google (with the class filter), for a person to double-check |
| `offset` | Where this page starts |
| `next_offset` | The `:offset` for the next page, or `nil` on the last one |

## Errors

| Error | Meaning |
|-------|---------|
| `{:error, :invalid_dates}` | `check_out` is not after `check_in`; no request was made |
| `{:error, :invalid_hotel_classes}` | A class outside `2..5`; no request was made |
| `{:error, :invalid_offset}` | A negative or non-integer `:offset`; no request was made |
| `{:error, {:http_status, 429}}` | Google rate-limited the IP (see [Rate limiting](#rate-limiting)) |
| `{:error, {:http_status, status}}` | Any other non-200 response |
| `{:error, :data_block_not_found}` | The page came without the data block: a consent/"Verifying…" page, or Google changed the page |
| `{:error, :invalid_data_block}` | The data block is not valid JSON anymore |
| `{:error, %Req.TransportError{}}` | Network failure |

A record whose shape changed yields `nil` fields, never a crash. An empty list means Google found nothing for the place.

## Coverage

Measured on 1 December 2026, one night on 15 December, about 20 properties per search:

| Town | Properties | With price |
|------|-----------|------------|
| Chapecó-SC | 20 | 20 |
| Garanhuns-PE | 20 | 13 |
| Parintins-AM | 20 | 11 |
| Serrinha-BA | 20 | 5 |
| Itabaiana-SE | 20 | 2 |
| Tauá-CE | 16 | 0 |

The list always comes; the price only when a booking site sells the room. In very small towns most guesthouses are not on booking sites, and the list is still useful to know whom to call.

## Rate limiting

Google rate-limits bursts from one IP: after dozens of searches in a row it redirects to `/sorry` and answers **HTTP 429**. Req retries 429 with backoff (3 attempts by default); after that the error surfaces. Normal interactive use — one search per quote — stays well below the limit. Avoid batch jobs that loop over many cities without pauses.

## How it works

1. **`FetchHotel.ProtoEncoder`** builds the `ts` parameter — a protobuf message, base64url without padding:

   ```
   1: 1
   2: { 1: {1: 3} ...one per adult...  2: 0 }
   3: { 1: {2: {1: {1: 3}}}
        2: { 2: { 1: check_in  {1: year, 2: month, 3: day}
                  2: check_out
                  3: nights }
             6: {2: 0} } }
   5: { 1: { 2: [4, 5] } }      ...only with :hotel_classes...
   ```

   Decoded from a real Google Hotels URL; the test suite asserts the encoder reproduces it byte for byte.

   The next page is the `qs` parameter, also decoded from Google's own "next" button: `{2: base64({1: offset}), 7: 13}` (`ProtoEncoder.encode_qs/1`). Google steps by 18.

2. **`FetchHotel.Client`** GETs `https://www.google.com/travel/search` with `q`, `ts`, `hl`, `curr`, `gl` and, past the first page, `qs`. The page is server-rendered: no JavaScript is needed.

3. **`FetchHotel.Parser`** extracts `AF_initDataCallback({key: 'ds:0', ... data: [...]})` and collects every property record — the lists under the map key `"397419284"` — by walking the payload, so a wrapper that moves does not break it. Record indices:

   | Index | Content |
   |-------|---------|
   | `[1]` | name |
   | `[2][0]` | `[latitude, longitude]` |
   | `[2][29][2]` | hotel website |
   | `[3]` | `[class_label, stars]` or `nil` |
   | `[5][1][0][1][0]` | first photo |
   | `[6][2][1]` | price `[display, nil, exact, nil, amount]` or `nil` |
   | `[6][2][21][0][0]` | site behind the price `[name, id, "", [logo]]`, when named |
   | `[6][2][8]` | stay `[[y, m, d], [y, m, d], nights, ...]` |
   | `[6][2][15]` | currency |
   | `[7][0]` | `[rating, reviews]` or `nil` |
   | `[20]` | property token |

4. **`FetchHotel`** ties it together and returns `{:ok, {metadata, hotels}}`.

Same layout as `fetch_flight`: facade, `Client`, `ProtoEncoder`, `Parser`, `Types`, real fixtures.

## Tests and fixtures

```bash
mix test                      # offline, against real pages in test/fixtures
mix test --only integration   # one live request to Google
```

`test/fixtures/` holds real pages trimmed to the `ds:0` script (Garanhuns-PE, many prices; Itabaiana-SE, few prices; Itajaí-SC with only 4 and 5 stars, a short last page). To refresh one:

```bash
TS=$(mix run -e 'IO.puts FetchHotel.ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-16], 2)')
curl -s -A "Mozilla/5.0" "https://www.google.com/travel/search?q=hot%C3%A9is%20em%20Garanhuns%20PE&hl=pt-BR&gl=br&curr=BRL&ts=$TS" -o page.html
```

then keep only the `<script>` that contains `AF_initDataCallback({key: 'ds:0'` (the full page is ~2.7 MB; the block is ~200 KB) and update the expected values in `test/fetch_hotel/parser_test.exs`.

## When Google changes the page

Symptoms: `{:error, :data_block_not_found}` for every city, or hotels with all fields `nil`.

1. Fetch a fresh page as above and search for a hotel name you know.
2. If the name is inside `AF_initDataCallback({key: 'ds:0'`, look for the record key (`"397419284"`) and compare the indices with the table above.
3. If the data moved to another block (`ds:1`, ...), update `@data_block` in `FetchHotel.Parser`.
4. Add the new page as a fixture before changing the parser.

## Limitations

- Undocumented page: it can change without notice (see above).
- Public prices only; no negotiated or corporate rates, no availability guarantee.
- One price per property (the lowest shown). Its source is named only on some records; the full per-site list (Booking, Agoda, …) lives on the property page, not on the results page.
- About 20 properties per page; more pages are more requests (and more chance of a 429).
- No children in the party yet (`ts` field 2 is always `0` children).

## Versioning

Semantic versioning, Git tags `vX.Y.Z`. Pin the tag in `mix.exs`. A parser fix for a Google page change is a patch release.

## License

MIT — see [LICENSE](LICENSE).
