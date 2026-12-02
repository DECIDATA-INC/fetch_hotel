defmodule FetchHotelTest do
  use ExUnit.Case, async: true

  @fixture Path.expand("fixtures/garanhuns_2026_12_15.html", __DIR__)

  test "get_hotels/2 builds the search, fetches and parses" do
    Req.Test.stub(FacadeOk, fn conn ->
      assert conn.query_params["q"] == "hotels in Garanhuns PE"

      assert conn.query_params["ts"] ==
               FetchHotel.ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-16], 2)

      Plug.Conn.send_resp(conn, 200, File.read!(@fixture))
    end)

    query = %{
      location: "Garanhuns PE",
      check_in: ~D[2026-12-15],
      check_out: ~D[2026-12-16],
      adults: 2
    }

    assert {:ok, {meta, hotels}} =
             FetchHotel.get_hotels(query, req_options: [plug: {Req.Test, FacadeOk}])

    assert meta.check_in == ~D[2026-12-15]
    assert length(hotels) == 20
  end

  test "offset and hotel_classes reach the request, and next_offset says where to go" do
    Req.Test.stub(FacadePage, fn conn ->
      assert conn.query_params["qs"] == FetchHotel.ProtoEncoder.encode_qs(18)

      assert conn.query_params["ts"] ==
               FetchHotel.ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-16], 1, [4, 5])

      Plug.Conn.send_resp(conn, 200, File.read!(@fixture))
    end)

    query = %{
      location: "Garanhuns PE",
      check_in: ~D[2026-12-15],
      check_out: ~D[2026-12-16],
      hotel_classes: [5, 4]
    }

    assert {:ok, {meta, [_ | _]}} =
             FetchHotel.get_hotels(query, offset: 18, req_options: [plug: {Req.Test, FacadePage}])

    assert meta.offset == 18
    assert meta.next_offset == 36
    # The link opens the same filtered search.
    assert meta.link =~
             FetchHotel.ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-16], 1, [4, 5])
  end

  test "the first page sends no qs" do
    Req.Test.stub(FacadeFirst, fn conn ->
      refute Map.has_key?(conn.query_params, "qs")
      Plug.Conn.send_resp(conn, 200, File.read!(@fixture))
    end)

    query = %{location: "Garanhuns PE", check_in: ~D[2026-12-15], check_out: ~D[2026-12-16]}

    assert {:ok, {%{offset: 0, next_offset: 18}, _}} =
             FetchHotel.get_hotels(query, req_options: [plug: {Req.Test, FacadeFirst}])
  end

  test "a short page is the last one: next_offset is nil" do
    # Itajaí SC with only 4 and 5 stars: 11 hotels, the whole result.
    html = File.read!(Path.expand("fixtures/itajai_4_5_estrelas_2026_12_20.html", __DIR__))
    Req.Test.stub(FacadeLast, &Plug.Conn.send_resp(&1, 200, html))

    query = %{
      location: "Itajaí SC",
      check_in: ~D[2026-12-20],
      check_out: ~D[2026-12-21],
      hotel_classes: [4, 5]
    }

    assert {:ok, {meta, hotels}} =
             FetchHotel.get_hotels(query, req_options: [plug: {Req.Test, FacadeLast}])

    assert length(hotels) == 11
    assert Enum.all?(hotels, &(&1.hotel_class in [4, 5]))
    assert meta.next_offset == nil
  end

  test "hotel classes outside 2..5 are refused before any request" do
    query = %{
      location: "X",
      check_in: ~D[2026-12-15],
      check_out: ~D[2026-12-16],
      hotel_classes: [1]
    }

    assert {:error, :invalid_hotel_classes} = FetchHotel.get_hotels(query)
  end

  test "a negative offset is refused" do
    query = %{location: "X", check_in: ~D[2026-12-15], check_out: ~D[2026-12-16]}
    assert {:error, :invalid_offset} = FetchHotel.get_hotels(query, offset: -1)
  end

  test "Portuguese queries use 'hotéis em'" do
    assert FetchHotel.search_text("Garanhuns PE", "pt-BR") == "hotéis em Garanhuns PE"
    assert FetchHotel.search_text("Garanhuns PE", "en") == "hotels in Garanhuns PE"
  end

  test "invalid dates are refused before any request" do
    query = %{location: "X", check_in: ~D[2026-12-15], check_out: ~D[2026-12-15]}
    assert {:error, :invalid_dates} = FetchHotel.get_hotels(query)
  end

  @tag :integration
  test "live: Garanhuns returns hotels with prices" do
    in_two_weeks = Date.add(Date.utc_today(), 14)

    assert {:ok, {_meta, [_ | _] = hotels}} =
             FetchHotel.get_hotels(
               %{
                 location: "Garanhuns PE",
                 check_in: in_two_weeks,
                 check_out: Date.add(in_two_weeks, 1)
               },
               language: "pt-BR",
               currency: "BRL",
               country: "BR"
             )

    assert Enum.any?(hotels, & &1.price)
  end

  @tag :integration
  test "live: the second page brings other hotels, and the class filter holds" do
    in_two_weeks = Date.add(Date.utc_today(), 14)
    opts = [language: "pt-BR", currency: "BRL", country: "BR"]

    query = %{
      location: "Itajaí SC",
      check_in: in_two_weeks,
      check_out: Date.add(in_two_weeks, 1)
    }

    assert {:ok, {%{next_offset: next}, first}} = FetchHotel.get_hotels(query, opts)
    assert is_integer(next)

    assert {:ok, {_meta, second}} = FetchHotel.get_hotels(query, [offset: next] ++ opts)
    assert second != []

    # Google's ranking shifts a little between requests, so a hotel can show
    # up on both pages now and then; most of the second page is new.
    repeated = MapSet.intersection(MapSet.new(first, & &1.id), MapSet.new(second, & &1.id))
    assert MapSet.size(repeated) < length(second) / 2

    assert {:ok, {_meta, stars}} =
             FetchHotel.get_hotels(Map.put(query, :hotel_classes, [4, 5]), opts)

    assert stars != []
    assert Enum.all?(stars, &(&1.hotel_class in [4, 5]))
  end
end
