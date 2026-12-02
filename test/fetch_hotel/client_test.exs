defmodule FetchHotel.ClientTest do
  use ExUnit.Case, async: true

  alias FetchHotel.Client

  test "sends q, ts, hl, curr and gl to /travel/search" do
    Req.Test.stub(ClientOk, fn conn ->
      assert conn.request_path == "/travel/search"
      params = conn.query_params
      assert params["q"] == "hotéis em Garanhuns"
      assert params["ts"] == "TS"
      assert params["hl"] == "pt-BR"
      assert params["curr"] == "BRL"
      assert params["gl"] == "BR"
      assert Plug.Conn.get_req_header(conn, "accept-language") == ["pt-BR,pt;q=0.9"]
      Plug.Conn.send_resp(conn, 200, "<html>ok</html>")
    end)

    assert {:ok, "<html>ok</html>"} =
             Client.fetch("hotéis em Garanhuns", "TS", "pt-BR", "BRL", "BR",
               plug: {Req.Test, ClientOk}
             )
  end

  test "extra params (the page's qs) go along" do
    Req.Test.stub(ClientQs, fn conn ->
      assert conn.query_params["qs"] == "EgRDQkk9OA0"
      Plug.Conn.send_resp(conn, 200, "ok")
    end)

    assert {:ok, "ok"} =
             Client.fetch("q", "TS", "en", "USD", nil, [plug: {Req.Test, ClientQs}],
               qs: "EgRDQkk9OA0"
             )
  end

  test "non-200 is {:http_status, status}" do
    Req.Test.stub(ClientErr, &Plug.Conn.send_resp(&1, 429, "slow down"))

    assert {:error, {:http_status, 429}} =
             Client.fetch("q", "TS", "en", "USD", nil, plug: {Req.Test, ClientErr}, retry: false)
  end
end
