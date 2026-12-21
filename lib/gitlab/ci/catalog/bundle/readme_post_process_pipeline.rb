# frozen_string_literal: true

module Gitlab
  module Ci
    module Catalog
      module Bundle
        # @note The filter runs before UploadLinkFilter, which would otherwise point `/uploads/` links at this cell.
        class ReadmePostProcessPipeline < ::Banzai::Pipeline::PostProcessPipeline
          def self.filters
            @filters ||= super
              .dup
              .insert_before(::Banzai::Filter::UploadLinkFilter, ReadmeLinkFilter)
              .freeze
          end
        end
      end
    end
  end
end
