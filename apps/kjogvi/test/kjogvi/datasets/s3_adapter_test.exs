defmodule Kjogvi.Datasets.S3AdapterTest do
  # Not async: swaps the global ex_aws credentials.
  use ExUnit.Case, async: false

  @moduletag :capture_log

  alias Kjogvi.Datasets.S3Adapter

  describe "without resolvable credentials" do
    setup do
      original = Application.get_all_env(:ex_aws)

      on_exit(fn ->
        for key <- [:access_key_id, :secret_access_key, :awscli_credentials] do
          case Keyword.fetch(original, key) do
            {:ok, value} -> Application.put_env(:ex_aws, key, value)
            :error -> Application.delete_env(:ex_aws, key)
          end
        end
      end)

      %{config: [bucket: "snapshots", region: "us-east-1"]}
    end

    test "reports missing credentials when they resolve to nil", %{config: config} do
      Application.put_env(:ex_aws, :access_key_id, nil)
      Application.put_env(:ex_aws, :secret_access_key, nil)

      assert S3Adapter.read(config, "a.csv") == {:error, :missing_credentials}
      assert S3Adapter.write(config, "a.csv", "x") == {:error, :missing_credentials}
      assert S3Adapter.last_modified(config, "a.csv") == {:error, :missing_credentials}
    end

    test "reports missing credentials when resolving them raises", %{config: config} do
      Application.put_env(:ex_aws, :awscli_credentials, %{})
      Application.put_env(:ex_aws, :access_key_id, [{:awscli, "missing", 30}])
      Application.put_env(:ex_aws, :secret_access_key, [{:awscli, "missing", 30}])

      assert S3Adapter.read(config, "a.csv") == {:error, :missing_credentials}
    end
  end

  test "reports rejected credentials without the S3 response" do
    defmodule ForbiddenClient do
      def request(_method, _url, _body, _headers, _opts) do
        {:ok, %{status_code: 403, headers: [], body: "<Error/>"}}
      end
    end

    original = Application.get_env(:ex_aws, :http_client)
    Application.put_env(:ex_aws, :http_client, ForbiddenClient)
    on_exit(fn -> Application.put_env(:ex_aws, :http_client, original) end)

    config = [
      bucket: "snapshots",
      region: "us-east-1",
      access_key_id: "id",
      secret_access_key: "secret"
    ]

    assert S3Adapter.read(config, "a.csv") == {:error, :access_denied}
  end

  describe "parse_http_date/1" do
    test "parses an RFC 7231 Last-Modified value" do
      assert {:ok, ~U[2009-10-12 17:50:00Z]} =
               S3Adapter.parse_http_date("Mon, 12 Oct 2009 17:50:00 GMT")
    end

    test "rejects malformed values" do
      assert {:error, {:invalid_http_date, _}} = S3Adapter.parse_http_date("not a date")

      assert {:error, {:invalid_http_date, _}} =
               S3Adapter.parse_http_date("Mon, 12 Okt 2009 17:50:00 GMT")

      assert {:error, {:invalid_http_date, _}} =
               S3Adapter.parse_http_date("Mon, 12 Oct 2009 17:50:00 CET")
    end
  end
end
