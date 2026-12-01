defmodule FetchHotel.ParserTest do
  use ExUnit.Case, async: true

  alias FetchHotel.{Hotel, Parser, Price}

  @fixtures Path.expand("../fixtures", __DIR__)

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  describe "real page — Garanhuns, 2026-12-15 → 16, BRL" do
    setup do
      {:ok, {meta, hotels}} = Parser.parse(fixture("garanhuns_2026_12_15.html"))
      %{meta: meta, hotels: hotels}
    end

    test "reads the 20 properties in page order", %{hotels: hotels} do
      assert length(hotels) == 20
      assert hd(hotels).name == "Mini Suite Sossego"
    end

    test "a hotel with price, rating, class, coordinates, website and id", %{hotels: hotels} do
      palace = Enum.find(hotels, &(&1.name == "Garanhuns Palace Hotel"))

      assert %Hotel{
               rating: 4.3,
               reviews: 1289,
               hotel_class: 5,
               hotel_class_label: "Hotel 5 estrelas",
               latitude: -8.8847141,
               longitude: -36.4819518,
               website: "https://www.garanhunspalace.com.br/",
               id: "ChgI27iyvvCT_uzDARoLL2cvMXRjeXhtYjIQAQ"
             } = palace

      assert %Price{amount: 353, exact: exact, display: display, currency: "BRL"} = palace.price
      assert_in_delta exact, 353.0, 1.0
      assert display =~ "353"
      assert palace.link =~ "/travel/hotels/entity/ChgI27iyvvCT_uzDARoLL2cvMXRjeXhtYjIQAQ"
    end

    test "every property comes with a photo", %{hotels: hotels} do
      assert Enum.all?(
               hotels,
               &String.starts_with?(&1.photo, "https://lh3.googleusercontent.com/")
             )
    end

    test "the price source, with its logo, when the record names it", %{hotels: hotels} do
      flat = Enum.find(hotels, &(&1.name == "Dark Flat Comfort"))

      assert %FetchHotel.Source{
               name: "Booking.com",
               logo: "https://www.gstatic.com/travel-hotels/branding/" <> _
             } =
               flat.price.source

      # The record of a hotel priced by Google itself names no site.
      palace = Enum.find(hotels, &(&1.name == "Garanhuns Palace Hotel"))
      assert palace.price.source == nil
    end

    test "13 of 20 come with a price; the others have price nil", %{hotels: hotels} do
      assert Enum.count(hotels, & &1.price) == 13
      assert %Hotel{price: nil} = Enum.find(hotels, &(&1.name == "Hotel Sesc Garanhuns"))
    end

    test "metadata carries the dates and currency of the search", %{meta: meta} do
      assert meta.check_in == ~D[2026-12-15]
      assert meta.check_out == ~D[2026-12-16]
      assert meta.currency == "BRL"
    end
  end

  test "small town (Itabaiana-SE): the list comes even where few have a price" do
    assert {:ok, {_meta, hotels}} = Parser.parse(fixture("itabaiana_2026_12_15.html"))
    assert length(hotels) == 20
    assert Enum.count(hotels, & &1.price) == 2

    sheik = Enum.find(hotels, &(&1.name == "Pousada do Sheik"))
    assert sheik.price == nil
    assert sheik.rating == 4.1
    assert sheik.reviews == 310
  end

  test "a page without the data block is an error, not an empty list" do
    assert {:error, :data_block_not_found} =
             Parser.parse("<html><body>Verifying...</body></html>")
  end

  test "a data block without hotels is an empty list" do
    html =
      ~s|<script>AF_initDataCallback({key: 'ds:0', hash: '1', data:[[null]], sideChannel: {}});</script>|

    assert {:ok, {_meta, []}} = Parser.parse(html)
  end
end
