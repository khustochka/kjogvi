defmodule Kjogvi.Jobs.BootstrapTest do
  # Not async: swaps the global Kjogvi.Datasets config.
  use Kjogvi.DataCase, async: false

  @moduletag :capture_log

  alias Kjogvi.Jobs.Bootstrap

  # An empty snapshot dir makes both restores fail with :enoent. The taxonomy
  # step imports the demo book pinned as the default in config/test.exs.
  setup do
    dir = Path.join(System.tmp_dir!(), "datasets_#{System.unique_integer([:positive])}")
    original_datasets = Application.get_env(:kjogvi, Kjogvi.Datasets)

    Application.put_env(:kjogvi, Kjogvi.Datasets,
      adapter: Kjogvi.Datasets.LocalAdapter,
      path: dir
    )

    on_exit(fn ->
      Application.put_env(:kjogvi, Kjogvi.Datasets, original_datasets)
      File.rm_rf(dir)
    end)

    :ok
  end

  test "holds a single exclusive slot" do
    job1 = Oban.insert!(Bootstrap.new(%{}))
    job2 = Oban.insert!(Bootstrap.new(%{}))

    assert job2.conflict?
    assert job2.id == job1.id
  end

  test "imports the taxonomy before failing on the missing location snapshot" do
    assert {:error, {:common_locations, :enoent}} = perform_job(Bootstrap, %{})

    assert Ornitho.Finder.Book.exists?("demo", "v1")
  end

  describe "error_message/1" do
    test "says that AWS access to the location datasets is missing" do
      message = Bootstrap.error_message({:common_locations, :missing_credentials})

      assert message =~ "no AWS access to the location datasets"
      assert message =~ "KJOGVI_DATASETS_ACCESS_KEY_ID"
    end

    test "does not dump response bodies or unrecognized reasons" do
      response = %{body: "<Error/>", headers: []}

      assert Bootstrap.error_message({:ebird_locations, {:http_error, 500, response}}) ==
               "eBird locations: S3 returned HTTP 500."

      refute Bootstrap.error_message({:common_locations, {:odd, "dump"}}) =~ "dump"
      refute Bootstrap.error_message("** (Oban.CrashError) dump") =~ "dump"
    end
  end

  test "skips a taxonomy that is already imported" do
    {:ok, _count} = Ornitho.Importer.Demo.V1.process_import()

    # Re-running would raise if the step did not skip the existing book.
    assert {:error, {:common_locations, :enoent}} = perform_job(Bootstrap, %{})
  end
end
