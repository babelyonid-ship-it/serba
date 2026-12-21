# frozen_string_literal: true

module EE
  module Projects
    module AfterImportWorker
      extend ::Gitlab::Utils::Override

      private

      # @note Deleting a mirror's staged upstream tags costs one ref write per
      #   upstream tag on the next sync, because the fetch has to stage every one
      #   of them again. The fetch prunes the namespace itself, so leaving it in
      #   place keeps it in step with the upstream.
      override :reserved_ref_prefixes
      def reserved_ref_prefixes
        super + [::Repository::MIRROR_TAG_REF_PREFIX]
      end
    end
  end
end
