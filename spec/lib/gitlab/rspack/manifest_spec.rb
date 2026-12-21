# frozen_string_literal: true

require 'spec_helper'
require 'json'

RSpec.describe Gitlab::Rspack::Manifest, feature_category: :tooling do
  let(:manifest) do
    <<-JSON
      {
        "errors": [],
        "assetsByChunkName": {
          "entry1": [ "entry1.js", "entry1-a.js" ],
          "entry2": "entry2.js"
        }
      }
    JSON
  end

  around do |example|
    described_class.clear_manifest!

    example.run

    described_class.clear_manifest!
  end

  shared_examples_for "a valid manifest" do
    it "returns single entry asset paths from the manifest" do
      expect(described_class.asset_paths("entry2")).to eq(["/public_path/entry2.js"])
    end

    it "returns multiple entry asset paths from the manifest" do
      expect(described_class.asset_paths("entry1")).to eq(["/public_path/entry1.js", "/public_path/entry1-a.js"])
    end

    it "errors on a missing entry point" do
      expect { described_class.asset_paths("herp") }.to raise_error(Gitlab::Rspack::Manifest::AssetMissingError)
    end
  end

  before do
    # Test that config variables work while we're here
    allow(Gitlab.config.webpack.dev_server).to receive_messages(host: 'hostname', port: 2000, https: false)
    allow(Gitlab.config.webpack).to receive_messages(
      public_path: 'public_path',
      output_dir: 'manifest_output'
    )
  end

  context "with dev server enabled" do
    before do
      allow(Gitlab.config.webpack.dev_server).to receive(:enabled).and_return(true)

      stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_return(body: manifest, status: 200)
    end

    describe ".asset_paths" do
      it_behaves_like "a valid manifest"

      it "errors if we can't find the manifest" do
        stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_raise(SocketError)

        expect { described_class.asset_paths("entry1") }.to raise_error(Gitlab::Rspack::Manifest::ManifestLoadError)
      end

      describe "webpack errors" do
        context "when webpack has 'Module build failed' errors in its manifest" do
          it "errors" do
            error_manifest = Gitlab::Json.parse(manifest).merge("errors" =>
              [
                "somethingModule build failed something",
                "I am an error"
              ]).to_json
            stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_return(body: error_manifest, status: 200)

            expect { described_class.asset_paths("entry1") }.to raise_error(Gitlab::Rspack::Manifest::CompileError)
          end
        end

        context "when webpack does not have 'Module build failed' errors in its manifest" do
          it "does not error" do
            error_manifest = Gitlab::Json.parse(manifest).merge("errors" => ["something went wrong"]).to_json
            stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_return(body: error_manifest, status: 200)

            expect { described_class.asset_paths("entry1") }.not_to raise_error
          end
        end

        it "does not error if errors is present but empty" do
          error_manifest = Gitlab::Json.parse(manifest).merge("errors" => []).to_json
          stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_return(body: error_manifest, status: 200)
          expect { described_class.asset_paths("entry1") }.not_to raise_error
        end
      end
    end

    describe ".entrypoint_paths" do
      it "errors when Rspack has 'Module build failed' errors in its manifest" do
        error_manifest = Gitlab::Json.parse(manifest).merge(
          "errors" => ["Module build failed"],
          "entrypoints" => { "entry1" => { "assets" => ["entry1.js"] } }
        ).to_json
        stub_request(:get, "http://hostname:2000/public_path/manifest.rspack.json").to_return(body: error_manifest, status: 200)

        expect { described_class.entrypoint_paths("entry1") }.to raise_error(Gitlab::Rspack::Manifest::CompileError)
      end
    end

    describe "dev server errors" do
      let(:original_error) { Errno::ECONNREFUSED.new("connect(2)") }

      before do
        allow(Gitlab::Rspack::FileLoader).to receive(:load).and_raise(
          Gitlab::Rspack::FileLoader::DevServerLoadError.new("http://localhost:3808/manifest", original_error)
        )
      end

      it "names the rspack service" do
        expect { described_class.asset_paths("entry1") }
          .to raise_error(Gitlab::Rspack::Manifest::ManifestLoadError, /gdk status rspack/)
      end
    end

    describe "dev server SSL errors" do
      let(:original_error) { OpenSSL::SSL::SSLError.new("wrong version number") }

      before do
        allow(Gitlab::Rspack::FileLoader).to receive(:load).and_raise(
          Gitlab::Rspack::FileLoader::DevServerSSLError.new("https://localhost:3808/manifest", original_error)
        )
      end

      it "names the rspack dev server" do
        expect { described_class.asset_paths("entry1") }
          .to raise_error(Gitlab::Rspack::Manifest::ManifestLoadError, /Could not connect to the rspack dev server/)
      end

      it "says the connection was over SSL when the dev server uses HTTPS" do
        allow(Gitlab.config.webpack.dev_server).to receive(:https).and_return(true)

        expect { described_class.asset_paths("entry1") }
          .to raise_error(Gitlab::Rspack::Manifest::ManifestLoadError, %r{at https://localhost:3808/manifest over SSL})
      end
    end
  end

  context "with dev server disabled" do
    before do
      allow(Gitlab.config.webpack.dev_server).to receive(:enabled).and_return(false)
      stub_file_read(::Rails.root.join("manifest_output/manifest.rspack.json"), content: manifest)
    end

    describe ".asset_paths" do
      it_behaves_like "a valid manifest"

      it "errors if we can't find the manifest" do
        stub_file_read(::Rails.root.join("manifest_output/manifest.rspack.json"), error: Errno::ENOENT)
        expect { described_class.asset_paths("entry1") }.to raise_error(Gitlab::Rspack::Manifest::ManifestLoadError)
      end
    end
  end
end
