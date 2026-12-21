# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Embedded Snippets', feature_category: :source_code_management do
  let_it_be(:snippet) { create(:personal_snippet, :public, :repository) }
  let(:capybara_host) { Capybara.current_session.server.host }
  let(:capybara_port) { Capybara.current_session.server.port }
  let(:blobs) { snippet.blobs.first(3) }

  it 'loads snippet', :js do
    expect_next_found_instance_of(PersonalSnippet) do |found_snippet|
      expect(found_snippet).to receive(:blobs).and_return(blobs)
    end

    script_url = "http://#{capybara_host}:#{capybara_port}#{snippet_path(snippet, format: 'js')}"
    embed_body = "<html><body><script src=\"#{script_url}\"></script></body></html>"

    rack_app = proc do
      ['200', { 'Content-Type' => 'text/html' }, [embed_body]]
    end

    server = Capybara::Server.new(rack_app)
    server.boot

    visit("http://#{server.host}:#{server.port}/embedded_snippet.html")

    wait_for_requests

    aggregate_failures do
      blobs.each do |blob|
        expect(page).to have_text(blob.path)
        expect(
          page.find(".snippet-file-content .blob-content[data-blob-id='#{blob.id}'] code")
        ).to have_text(blob.data.squish)
        raw_path = "-/snippets/#{snippet.id}/raw/master/#{blob.path}"

        expect(page).to have_link('Open raw', href: %r{#{raw_path}\?ref_type=heads\z})
        expect(page).to have_link('Download', href: %r{#{raw_path}\?inline=false&ref_type=heads\z})
      end
    end
  end
end
