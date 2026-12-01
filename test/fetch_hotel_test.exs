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
end
