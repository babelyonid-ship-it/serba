# frozen_string_literal: true

module EE
  module BulkImports # rubocop:disable Gitlab/BoundedContexts -- existing non-EE module is not bounded
    module FileTransfer
      module GroupConfig
        extend ::Gitlab::Utils::Override

        private

        override :file_relations
        def file_relations
          return super unless portable.licensed_feature_available?(:group_wikis)

          super + [::BulkImports::FileTransfer::BaseConfig::WIKI_RELATION]
        end

        # @note Direct transfer fetches group wikis over git, so only offline exports need the bundle
        override :skipped_relations
        def skipped_relations
          return super if offline?

          super + [::BulkImports::FileTransfer::BaseConfig::WIKI_RELATION]
        end
      end
    end
  end
end
