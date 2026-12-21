# frozen_string_literal: true

require 'fast_spec_helper'
require 'active_support/core_ext/string/inflections'

# Fails when a system check links to a doc heading that no longer exists,
# which would print a broken link in `gitlab:check` output.
RSpec.describe 'SystemCheck doc anchors', feature_category: :tooling do
  let(:repo_root) { File.expand_path('../../..', __dir__) }
  let(:system_check_globs) do
    [
      File.join(repo_root, 'lib/system_check/**/*.rb'),
      File.join(repo_root, 'ee/lib/system_check/**/*.rb'),
      File.join(repo_root, 'ee/lib/geo/system_check/**/*.rb')
    ]
  end

  let(:installation_guide_doc) { 'doc/install/self_compiled/_index.md' }

  def heading_to_anchor(heading_text)
    heading_text
      .sub(/\s+#+\s*\z/, '')
      .downcase
      .gsub(/[^\p{Word}\- ]/u, '')
      .tr(' ', '-')
  end

  def anchors_in_doc(relative_doc_path)
    full_path = File.join(repo_root, relative_doc_path)
    full_path = full_path.sub(%r{/index\.md\z}, '/_index.md') unless File.exist?(full_path)
    raise "Doc file not found: #{full_path}" unless File.exist?(full_path)

    in_fence = false
    File.readlines(full_path, chomp: true).filter_map do |line|
      if line.start_with?('```')
        in_fence = !in_fence
        next
      end

      next if in_fence

      match = line.match(/\A\#{1,6}\s+(.+)/)
      heading_to_anchor(match[1].strip) if match
    end.to_set
  end

  def system_check_ruby_files
    system_check_globs.flat_map { |glob| Dir.glob(glob) }
  end

  def see_installation_guide_sections
    found = Hash.new { |h, k| h[k] = [] }

    system_check_ruby_files.each do |path|
      rel = path.delete_prefix("#{repo_root}/")
      File.read(path).scan(/see_installation_guide_section\(\s*['"]([^'"]+)['"]/).flatten.each do |section|
        found[section] << rel
      end
    end

    found
  end

  def literal_doc_anchor_links
    found = []

    system_check_ruby_files.each do |path|
      rel = path.delete_prefix("#{repo_root}/")
      File.read(path).scan(%r{['"](doc/[^'"#\s]+\.md#[^'"]+)['"]}).flatten.each do |link|
        next if link.include?('#{')

        found << [link, rel]
      end
    end

    found.uniq
  end

  describe 'see_installation_guide_section anchors' do
    let(:sections) { see_installation_guide_sections }

    it 'discovers the current caller section names from source' do
      expect(sections.keys).to include(
        '9. GitLab',
        'Install the Service',
        'Install SysV init script'
      )
    end

    it 'maps every discovered section to an existing heading anchor', :aggregate_failures do
      doc_anchors = anchors_in_doc(installation_guide_doc)

      sections.each do |section, sources|
        anchor = section.parameterize

        expect(doc_anchors).to include(anchor),
          "Anchor '##{anchor}' (from see_installation_guide_section(#{section.inspect}) " \
            "in #{sources.join(', ')}) was not found in #{installation_guide_doc}."
      end
    end
  end

  describe 'literal doc path anchors' do
    let(:links) { literal_doc_anchor_links }

    it 'discovers the redis_version_check literal doc link from source' do
      expect(links.map(&:first)).to include(
        'doc/administration/redis/replication_and_failover_external.md#requirements'
      )
    end

    it 'resolves every literal doc/...md#anchor to a real heading', :aggregate_failures do
      links.each do |link, source|
        doc_path, anchor = link.split('#', 2)
        doc_anchors = anchors_in_doc(doc_path)

        expect(doc_anchors).to include(anchor),
          "Anchor '##{anchor}' not found in #{doc_path} (referenced from #{source})."
      end
    end
  end
end
