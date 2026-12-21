# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Catalog::Bundle::ReadmeLinkFilter, feature_category: :pipeline_composition do
  include FilterSpecHelper

  let(:source) { { server_fqdn: 'gitlab.com', full_path: 'components/sast', ref: 'v1.2.0' } }
  let(:base) { 'https://gitlab.com/components/sast' }

  def rewrite(html)
    filter(html, bundled_readme_source: source)
  end

  def link(href)
    rewrite(%(<a href="#{href}">x</a>)).at_css('a')
  end

  it 'requires the bundled readme source' do
    expect { filter('<a href="a.md">x</a>', {}) }.to raise_error(ArgumentError, /bundled_readme_source/)
  end

  it 'points a relative link at the blob on the release tag' do
    expect(link('docs/usage.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/usage.md")
  end

  it 'keeps the original link' do
    expect(link('docs/usage.md')['data-canonical-src']).to eq('docs/usage.md')
  end

  it 'resolves a root-relative link against the repository root' do
    expect(link('/templates/sast.yml')['href']).to eq("#{base}/-/blob/v1.2.0/templates/sast.yml")
  end

  it 'does not let a parent path leave the repository' do
    expect(link('../../docs/./usage.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/usage.md")
  end

  it 'keeps the query and fragment' do
    expect(link('docs/usage.md?plain=1#inputs')['href']).to eq("#{base}/-/blob/v1.2.0/docs/usage.md?plain=1#inputs")
  end

  it 'keeps escaped characters in the path escaped once', :aggregate_failures do
    expect(link('docs/my%20file.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/my%20file.md")
    expect(link('docs/c%23.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/c%23.md")
    expect(link('docs/what%3F.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/what%3F.md")
  end

  it 'escapes the tag' do
    source[:ref] = '1.2.0-rc.1+build.1'

    expect(link('docs/usage.md')['href']).to eq("#{base}/-/blob/1.2.0-rc.1%2Bbuild.1/docs/usage.md")
  end

  it 'points embedded files at the raw file', :aggregate_failures do
    image = rewrite('<img src="images/logo.png" data-src="images/logo.png">').at_css('img')
    video = rewrite('<video src="media/demo.mp4"></video>').at_css('video')

    expect(image['src']).to eq("#{base}/-/raw/v1.2.0/images/logo.png")
    expect(image['data-src']).to eq("#{base}/-/raw/v1.2.0/images/logo.png")
    expect(video['src']).to eq("#{base}/-/raw/v1.2.0/media/demo.mp4")
  end

  it 'points uploads at the project uploads', :aggregate_failures do
    expect(link('/uploads/abc123/logo.png')['href']).to eq("#{base}/uploads/abc123/logo.png")
    expect(link('/uploads/abc123/my%20logo.png')['href']).to eq("#{base}/uploads/abc123/my%20logo.png")
  end

  it 'treats a relative uploads path as a repository file, like the source readme' do
    expect(link('uploads/setup.md')['href']).to eq("#{base}/-/blob/v1.2.0/uploads/setup.md")
  end

  context 'when the source instance has a relative URL root' do
    let(:source) { { server_fqdn: 'example.com:8080/gitlab', full_path: 'components/sast', ref: 'v1.2.0' } }

    let(:base) { 'https://example.com:8080/gitlab/components/sast' }

    it 'keeps the relative URL root', :aggregate_failures do
      expect(link('docs/usage.md')['href']).to eq("#{base}/-/blob/v1.2.0/docs/usage.md")
      expect(link('/uploads/abc123/logo.png')['href']).to eq("#{base}/uploads/abc123/logo.png")
    end
  end

  it 'leaves anchors, absolute and protocol-relative links alone', :aggregate_failures do
    expect(link('#inputs')['href']).to eq('#inputs')
    expect(link('https://example.com/a')['href']).to eq('https://example.com/a')
    expect(link('mailto:someone@example.com')['href']).to eq('mailto:someone@example.com')
    expect(link('//example.com/a')['href']).to eq('//example.com/a')
  end

  it 'leaves an image placeholder data URI alone' do
    image = rewrite('<img src="data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw==">')

    expect(image.at_css('img')['src']).to start_with('data:image/gif')
  end

  it 'leaves reference links alone' do
    reference = rewrite('<a class="gfm" href="/someone">@someone</a>').at_css('a')

    expect(reference['href']).to eq('/someone')
  end

  it 'leaves an invalid URI alone', :aggregate_failures do
    invalid = link('http://[invalid')

    expect(invalid['href']).to eq('http://[invalid')
    expect(invalid['data-canonical-src']).to be_nil
  end
end
