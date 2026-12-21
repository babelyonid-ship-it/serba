# frozen_string_literal: true

module Gitlab
  module DependencyLinker
    class PodspecJsonLinker < JsonLinker
      include Cocoapods

      self.file_type = :podspec_json

      private

      def link_dependencies
        return unless json.is_a?(Hash)

        link_json('name', json["name"]) { |value| package_url(value) }
        link_json('license') { |value| license_url(value) }
        link_json(%w[homepage git], URL_REGEX, &:itself)

        link_packages_at_key("dependencies") { |value| package_url(value) }

        subspecs = json["subspecs"]
        return unless subspecs.is_a?(Array)

        subspecs.each do |subspec|
          link_packages_at_key("dependencies", subspec) { |value| package_url(value) }
        end
      end

      def link_packages_at_key(key, root = json, &url_proc)
        return unless root.is_a?(Hash)

        dependencies = root[key]
        return unless dependencies.is_a?(Hash)

        dependencies.each_key do |name|
          link_regex(/"(?<name>#{Regexp.escape(name)})":\s*\[/, &url_proc)
        end
      end
    end
  end
end
