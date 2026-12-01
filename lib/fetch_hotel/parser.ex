defmodule FetchHotel.Parser do
  @moduledoc """
  Parses the Google Hotels results page into structured hotel data.

  The page embeds its data in `AF_initDataCallback({key: 'ds:0', ... data: [...]})`.
  Each property is a record under the map key `"397419284"` (a protobuf field
  number, stable across searches). Record indices, discovered on real pages
  (Garanhuns-PE and Itabaiana-SE, Dec 2026):

    * `[1]` name
    * `[2][0]` `[latitude, longitude]`; `[2][29][2]` the hotel's website
    * `[3]` `[class_label, stars]` (e.g. `["Hotel 5 estrelas", 5]`) or nil
    * `[5][1][0][1][0]` the first photo
    * `[6][2][1]` price `[display, nil, exact, nil, amount]` or nil;
      `[6][2][21][0][0]` the site behind it `[name, id, "", [logo]]`, when named;
      `[6][2][8]` the stay `[[y, m, d], [y, m, d], nights, ...]`;
      `[6][2][15]` the currency
    * `[7][0]` `[rating, reviews]` or nil
    * `[20]` the property token (the id in `/travel/hotels/entity/<id>`)

  The record list is found by walking the payload, not by a fixed path, so a
  wrapper that moves does not break it. A record that changes shape yields
  `nil` fields, never a crash.
  """

  alias FetchHotel.{Hotel, Metadata, Price, Source}

  @record_key "397419284"
  @entity_url "https://www.google.com/travel/hotels/entity/"

  @doc "Parse the page HTML into `{:ok, {Metadata.t(), [Hotel.t()]}}`."
  @spec parse(binary()) :: {:ok, {Metadata.t(), [Hotel.t()]}} | {:error, term()}
  def parse(html) when is_binary(html) do
    with {:ok, payload} <- extract_payload(html) do
      records = payload |> collect_records([]) |> Enum.reverse() |> Enum.uniq_by(&at(&1, [20]))
      {:ok, {metadata(records), Enum.map(records, &hotel/1)}}
    end
  end

  @data_block ~r/AF_initDataCallback\(\{key: 'ds:0'.*?data:(.*?), sideChannel: \{\}\}\);/s

  defp extract_payload(html) do
    with [json] <- Regex.run(@data_block, html, capture: :all_but_first),
         {:ok, payload} <- Jason.decode(json) do
      {:ok, payload}
    else
      nil -> {:error, :data_block_not_found}
      {:error, _} -> {:error, :invalid_data_block}
    end
  end

  defp collect_records(%{@record_key => [record | _]} = map, acc) when is_list(record) do
    acc = if is_binary(at(record, [1])), do: [record | acc], else: acc
    map |> Map.delete(@record_key) |> collect_records(acc)
  end

  defp collect_records(map, acc) when is_map(map),
    do: Enum.reduce(map, acc, fn {_k, v}, acc -> collect_records(v, acc) end)

  defp collect_records(list, acc) when is_list(list),
    do: Enum.reduce(list, acc, &collect_records/2)

  defp collect_records(_other, acc), do: acc

  defp hotel(record) do
    id = string(at(record, [20]))

    %Hotel{
      id: id,
      name: at(record, [1]),
      price: price(record),
      rating: number(at(record, [7, 0, 0])),
      reviews: integer(at(record, [7, 0, 1])),
      hotel_class: integer(at(record, [3, 1])),
      hotel_class_label: string(at(record, [3, 0])),
      latitude: number(at(record, [2, 0, 0])),
      longitude: number(at(record, [2, 0, 1])),
      website: string(at(record, [2, 29, 2])),
      photo: string(at(record, [5, 1, 0, 1, 0])),
      link: id && @entity_url <> id
    }
  end

  defp price(record) do
    case at(record, [6, 2, 1]) do
      [display, _, exact, _, amount | _] when is_integer(amount) ->
        %Price{
          amount: amount,
          exact: number(exact),
          display: display |> string() |> normalize_spaces(),
          currency: string(at(record, [6, 2, 15])),
          source: source(at(record, [6, 2, 21, 0, 0]))
        }

      _ ->
        nil
    end
  end

  defp source([name | rest]) when is_binary(name) and name != "" do
    logo =
      case rest do
        [_id, _, [url | _] | _] when is_binary(url) -> absolute(url)
        _ -> nil
      end

    %Source{name: name, logo: logo}
  end

  defp source(_), do: nil

  # Logos come protocol-relative (`//www.gstatic.com/...`).
  defp absolute("//" <> _ = url), do: "https:" <> url
  defp absolute(url), do: url

  # The stay and currency come from the first record that has a price.
  defp metadata(records) do
    case Enum.find(records, &is_list(at(&1, [6, 2, 8]))) do
      nil ->
        %Metadata{}

      record ->
        %Metadata{
          check_in: date(at(record, [6, 2, 8, 0])),
          check_out: date(at(record, [6, 2, 8, 1])),
          currency: string(at(record, [6, 2, 15]))
        }
    end
  end

  defp date([y, m, d]) when is_integer(y) and is_integer(m) and is_integer(d) do
    case Date.new(y, m, d) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  defp date(_), do: nil

  defp at(value, []), do: value

  defp at(list, [i | rest]) when is_list(list) and is_integer(i),
    do: list |> Enum.at(i) |> at(rest)

  defp at(_value, _path), do: nil

  defp number(n) when is_number(n), do: n * 1.0
  defp number(_), do: nil

  defp integer(n) when is_integer(n), do: n
  defp integer(_), do: nil

  defp string(s) when is_binary(s), do: s
  defp string(_), do: nil

  defp normalize_spaces(nil), do: nil
  defp normalize_spaces(s), do: String.replace(s, " ", " ")
end
