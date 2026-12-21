# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Organization Artifact Registry artifact page', :js, :with_current_organization,
  feature_category: :artifact_registry do
  include MobileHelpers

  include_context 'with a signed-in organization member and an active Artifact Registry'
  include_context 'with a repository the Artifact Registry client returns'

  let(:artifact_id) { '01937b2e-0000-7000-8000-000000000001' }

  describe 'a package the schema resolves' do
    let(:name) { 'maven-repository' }
    let(:format) { 'maven' }

    let(:package) do
      ::ArtifactRegistry::MavenPackage.new(
        'id' => artifact_id,
        'group_id' => 'com.example.payments',
        'artifact_id' => 'payment-core'
      )
    end

    let(:versions_page) do
      ::ArtifactRegistry::Page.new(
        nodes: [
          ::ArtifactRegistry::Version.new(
            'id' => '01937b2e-0000-7000-8000-000000000101',
            'version' => '3.2.1',
            'created_at' => '2026-06-10T00:00:00Z'
          ),
          ::ArtifactRegistry::Version.new(
            'id' => '01937b2e-0000-7000-8000-000000000102',
            'version' => '2.0.0',
            'created_at' => '2026-04-02T00:00:00Z'
          )
        ]
      )
    end

    before do
      allow(client).to receive(:package)
        .with(slug: slug, repository_name: name, format: format, id: artifact_id)
        .and_return(package)
      allow(client).to receive(:versions)
        .with(hash_including(slug: slug, repository_name: name, format: format, package_id: artifact_id))
        .and_return(versions_page)

      visit "#{repositories_base_path}/#{name}/#{artifact_id}"
    end

    it 'passes axe automated accessibility testing' do
      expect(find_by_testid('artifact-name')).to have_text('com.example.payments:payment-core')
      expect(page).to have_css('[data-testid="version-name"]', text: '3.2.1')
      expect(page).to be_axe_clean.within_testid('repositories-shell')
    end

    it 'passes axe automated accessibility testing with a version selected for a bulk delete', :aggregate_failures do
      check Kernel.format(s_('ArtifactRegistry|Select version %{version}'), version: '3.2.1')

      expect(find_by_testid('selection-bar')).to have_text(
        Kernel.format(ns_('ArtifactRegistry|%{count} selected', 'ArtifactRegistry|%{count} selected', 1), count: 1)
      )
      expect(page).to be_axe_clean.within_testid('repositories-shell')

      click_button s_('ArtifactRegistry|Delete selected versions')

      expect(page).to have_css('.modal.show', text: s_('ArtifactRegistry|Delete versions?'))
      expect(page).to be_axe_clean.within('.modal.show')
    end

    it 'selects the page from the Select all checkbox above the stacked table', :aggregate_failures do
      resize_screen_sm

      expect(page).to have_unchecked_field(s_('ArtifactRegistry|Select all versions on this page'))
      expect(page).to be_axe_clean.within_testid('repositories-shell')

      check s_('ArtifactRegistry|Select all versions on this page')

      %w[3.2.1 2.0.0].each do |version|
        expect(page).to have_checked_field(
          Kernel.format(s_('ArtifactRegistry|Select version %{version}'), version: version)
        )
      end
      expect(find_by_testid('selection-bar')).to have_text(
        Kernel.format(ns_('ArtifactRegistry|%{count} selected', 'ArtifactRegistry|%{count} selected', 2), count: 2)
      )
      expect(page).to be_axe_clean.within_testid('repositories-shell')

      restore_window_size

      expect(page).to have_checked_field(s_('ArtifactRegistry|Select all versions on this page'), count: 1)
    end
  end

  describe 'a container image the schema resolves' do
    let(:name) { 'container-images' }
    let(:format) { 'docker' }

    let(:image) do
      ::ArtifactRegistry::Image.new('id' => artifact_id, 'name' => 'payment-service')
    end

    let(:manifests_page) do
      ::ArtifactRegistry::Page.new(
        nodes: [
          ::ArtifactRegistry::Manifest.new(
            'id' => '01937b2e-0000-7000-8000-000000000201',
            'digest' => 'sha256:3f2a9c1e7b4d8a6f0c5e2b9d1a7f4c8e6b3d0a9f2c5e8b1d4a7f0c3e6b9d2a5f',
            'media_type' => 'application/vnd.oci.image.index.v1+json',
            'artifact_type' => nil,
            'subject_digest' => nil,
            'size' => 2097152,
            'created_at' => '2026-06-10T00:00:00Z'
          ),
          ::ArtifactRegistry::Manifest.new(
            'id' => '01937b2e-0000-7000-8000-000000000202',
            'digest' => 'sha256:9e1d4b7a2c5f8e0b3d6a9c2f5e8b1d4a7c0f3e6b9d2a5c8f1e4b7d0a3c6f9e2b',
            'media_type' => 'application/vnd.oci.image.manifest.v1+json',
            'artifact_type' => nil,
            'subject_digest' => nil,
            'size' => 1048576,
            'created_at' => '2026-04-02T00:00:00Z'
          )
        ]
      )
    end

    before do
      allow(client).to receive(:image)
        .with(slug: slug, repository_name: name, format: format, id: artifact_id)
        .and_return(image)
      allow(client).to receive(:manifests)
        .with(hash_including(slug: slug, repository_name: name, format: format, image_id: artifact_id))
        .and_return(manifests_page)

      visit "#{repositories_base_path}/#{name}/#{artifact_id}"
    end

    it 'passes axe automated accessibility testing' do
      expect(find_by_testid('artifact-name')).to have_text('payment-service')
      expect(page).to have_css('[data-testid="manifest-digest"]', text: '3f2a9c1e7b4d')
      expect(page).to be_axe_clean.within_testid('repositories-shell')
    end

    it 'passes axe automated accessibility testing with a manifest selected for a bulk delete', :aggregate_failures do
      check Kernel.format(s_('ArtifactRegistry|Select manifest %{digest}'), digest: '3f2a9c1e7b4d')

      expect(find_by_testid('selection-bar')).to have_text(
        Kernel.format(ns_('ArtifactRegistry|%{count} selected', 'ArtifactRegistry|%{count} selected', 1), count: 1)
      )
      expect(page).to be_axe_clean.within_testid('repositories-shell')
    end

    it 'selects the page from the Select all checkbox above the stacked table', :aggregate_failures do
      resize_screen_sm

      expect(page).to have_unchecked_field(s_('ArtifactRegistry|Select all manifests on this page'))
      expect(page).to be_axe_clean.within_testid('repositories-shell')

      check s_('ArtifactRegistry|Select all manifests on this page')

      %w[3f2a9c1e7b4d 9e1d4b7a2c5f].each do |digest|
        expect(page).to have_checked_field(
          Kernel.format(s_('ArtifactRegistry|Select manifest %{digest}'), digest: digest)
        )
      end
      expect(find_by_testid('selection-bar')).to have_text(
        Kernel.format(ns_('ArtifactRegistry|%{count} selected', 'ArtifactRegistry|%{count} selected', 2), count: 2)
      )
      expect(page).to be_axe_clean.within_testid('repositories-shell')

      restore_window_size

      expect(page).to have_checked_field(s_('ArtifactRegistry|Select all manifests on this page'), count: 1)
    end
  end
end
