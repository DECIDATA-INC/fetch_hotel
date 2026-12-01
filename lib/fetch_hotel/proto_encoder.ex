defmodule FetchHotel.ProtoEncoder do
  @moduledoc """
  Builds the `ts` parameter Google Hotels uses for the stay: guests and dates,
  as a protobuf message, base64url without padding.

  Layout decoded from a real search URL (2 adults, 2026-12-15 → 2026-12-16):

      1: 1
      2: { 1: {1: 3}  ...one per adult...  2: 0 }
      3: { 1: {2: {1: {1: 3}}}
           2: { 2: { 1: check_in  {1: year, 2: month, 3: day}
                     2: check_out
                     3: nights }
                6: {2: 0} } }
  """

  @adult 3

  @doc "The `ts` value for `adults` guests from `check_in` to `check_out`."
  @spec encode_ts(Date.t(), Date.t(), pos_integer()) :: String.t()
  def encode_ts(%Date{} = check_in, %Date{} = check_out, adults)
      when is_integer(adults) and adults > 0 do
    nights = Date.diff(check_out, check_in)

    if nights < 1, do: raise(ArgumentError, "check_out must be after check_in")

    guests =
      List.duplicate(field(1, message(varint_field(1, @adult))), adults) ++ [varint_field(2, 0)]

    stay =
      message([
        field(1, message(field(2, message(field(1, message(varint_field(1, @adult))))))),
        field(
          2,
          message([
            field(
              2,
              message([
                field(1, date(check_in)),
                field(2, date(check_out)),
                varint_field(3, nights)
              ])
            ),
            field(6, message(varint_field(2, 0)))
          ])
        )
      ])

    [varint_field(1, 1), field(2, message(guests)), field(3, stay)]
    |> IO.iodata_to_binary()
    |> Base.url_encode64(padding: false)
  end

  defp date(%Date{year: y, month: m, day: d}),
    do: message([varint_field(1, y), varint_field(2, m), varint_field(3, d)])

  defp message(iodata), do: IO.iodata_to_binary(iodata)

  # Length-delimited field (wire type 2).
  defp field(number, bytes), do: [key(number, 2), varint(byte_size(bytes)), bytes]

  # Varint field (wire type 0).
  defp varint_field(number, value), do: [key(number, 0), varint(value)]

  defp key(number, wire_type), do: varint(Bitwise.bsl(number, 3) + wire_type)

  defp varint(n) when n < 128, do: <<n>>
  defp varint(n), do: <<Bitwise.band(n, 127) + 128>> <> varint(Bitwise.bsr(n, 7))
end
