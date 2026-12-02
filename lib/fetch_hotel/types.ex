defmodule FetchHotel.Source do
  @moduledoc """
  The booking site behind a price, as Google names it (e.g. `"Booking.com"`),
  with its logo. Only some records name it; Google-aggregated prices don't.
  """
  @type t :: %__MODULE__{name: String.t(), logo: String.t() | nil}
  defstruct [:name, :logo]
end

defmodule FetchHotel.Price do
  @moduledoc """
  The lowest nightly price Google shows for the stay, in the search currency.

  `amount` is the rounded value Google displays; `exact` is the unrounded one
  from the same record; `display` is the formatted text (e.g. `"R$ 353"`);
  `source` is the booking site behind it, when the record names one.
  """
  @type t :: %__MODULE__{
          amount: integer() | nil,
          exact: float() | nil,
          display: String.t() | nil,
          currency: String.t() | nil,
          source: FetchHotel.Source.t() | nil
        }
  defstruct [:amount, :exact, :display, :currency, :source]
end

defmodule FetchHotel.Hotel do
  @moduledoc """
  One property from the Google Hotels results page. Everything but `name` may
  be `nil`: small towns list guesthouses with no rating, class or price.
  """
  @type t :: %__MODULE__{
          id: String.t() | nil,
          name: String.t(),
          price: FetchHotel.Price.t() | nil,
          rating: float() | nil,
          reviews: non_neg_integer() | nil,
          hotel_class: 1..5 | nil,
          hotel_class_label: String.t() | nil,
          latitude: float() | nil,
          longitude: float() | nil,
          website: String.t() | nil,
          photo: String.t() | nil,
          link: String.t() | nil
        }
  defstruct [
    :id,
    :name,
    :price,
    :rating,
    :reviews,
    :hotel_class,
    :hotel_class_label,
    :latitude,
    :longitude,
    :website,
    :photo,
    :link
  ]
end

defmodule FetchHotel.Metadata do
  @moduledoc """
  What the page says about the search itself: the stay and the currency.
  `offset` is where this page starts; `next_offset` is the one to ask for the
  next page, `nil` when this page was the last.
  """
  @type t :: %__MODULE__{
          check_in: Date.t() | nil,
          check_out: Date.t() | nil,
          currency: String.t() | nil,
          link: String.t() | nil,
          offset: non_neg_integer(),
          next_offset: non_neg_integer() | nil
        }
  defstruct [:check_in, :check_out, :currency, :link, :next_offset, offset: 0]
end
