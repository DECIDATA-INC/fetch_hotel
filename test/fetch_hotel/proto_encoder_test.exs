defmodule FetchHotel.ProtoEncoderTest do
  use ExUnit.Case, async: true

  alias FetchHotel.ProtoEncoder

  # Captured from a real Google Hotels URL: 2 adults, 2026-12-15 → 2026-12-16.
  @ts_real "CAESCgoCCAMKAggDEAAaJAoGEgQKAggDEhoSFAoHCOoPEAwYDxIHCOoPEAwYEBgBMgIQAA"

  test "encodes the same ts Google Hotels uses for 2 adults and one night" do
    assert ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-16], 2) == @ts_real
  end

  test "one adult and three nights" do
    ts = ProtoEncoder.encode_ts(~D[2027-01-10], ~D[2027-01-13], 1)
    bin = Base.url_decode64!(ts, padding: false)

    # One {1: 3} per adult, plus the fixed one inside field 3: with 1 adult, 2.
    assert :binary.matches(bin, <<10, 2, 8, 3>>) |> length() == 2

    three =
      ~D[2027-01-10]
      |> ProtoEncoder.encode_ts(~D[2027-01-13], 3)
      |> Base.url_decode64!(padding: false)

    assert :binary.matches(three, <<10, 2, 8, 3>>) |> length() == 4
    # check-in 2027-01-10 and check-out 2027-01-13, then 3 nights
    assert bin =~ <<8, 235, 15, 16, 1, 24, 10>>
    assert bin =~ <<8, 235, 15, 16, 1, 24, 13>>
    assert bin =~ <<24, 3>>
  end

  # Captured from Google Hotels' own "next page" (Itajaí SC, Dec 2026): the
  # results from the 19th on.
  test "encodes the qs Google Hotels uses for the next page" do
    assert ProtoEncoder.encode_qs(18) == "EgRDQkk9OA0"
  end

  test "qs offsets above 127 are varints" do
    bin = Base.url_decode64!(ProtoEncoder.encode_qs(200), padding: false)
    <<0x12, len, inner::binary-size(len), 0x38, 0x0D>> = bin
    assert Base.decode64!(inner) == <<0x08, 0xC8, 0x01>>
  end

  # The hotel-class filter is field 5 of ts, as Google Hotels sends it for
  # "4 stars" + "5 stars": {5: {1: {2: [4, 5]}}}.
  test "hotel classes go into field 5 of ts" do
    sem = ProtoEncoder.encode_ts(~D[2026-12-20], ~D[2026-12-21], 1)
    com = ProtoEncoder.encode_ts(~D[2026-12-20], ~D[2026-12-21], 1, [4, 5])

    assert Base.url_decode64!(com, padding: false) ==
             Base.url_decode64!(sem, padding: false) <> <<0x2A, 6, 0x0A, 4, 0x12, 2, 4, 5>>

    assert ProtoEncoder.encode_ts(~D[2026-12-20], ~D[2026-12-21], 1, []) == sem
  end

  test "check-out must be after check-in" do
    assert_raise ArgumentError, fn ->
      ProtoEncoder.encode_ts(~D[2026-12-15], ~D[2026-12-15], 1)
    end
  end
end
