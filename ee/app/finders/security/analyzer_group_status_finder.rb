# frozen_string_literal: true

module Security
  class AnalyzerGroupStatusFinder
    include FinderMethods

    extend ::Gitlab::Utils::Override

    def initialize(group = nil, params = {}, statuses: nil)
      @group = group
      @params = params
      @statuses = statuses
    end

    def execute
      statuses = (@statuses || Security::AnalyzerNamespaceStatus.by_namespace(group)).to_a
      fill_in_missing_types(group, statuses)
      share_group(statuses)
    end

    private

    attr_reader :group, :params

    # @note Every status reads its group for authorisation and for the project count, so they share the
    #   loaded instance.
    def share_group(statuses)
      statuses.each { |status| status.association(:group).target = group }
    end

    def fill_in_missing_types(group, statuses)
      covered_types = statuses.map(&:analyzer_type)
      enum_types = Enums::Security.analyzer_types.keys.map(&:to_s)

      (enum_types - covered_types).each do |type|
        statuses << Security::AnalyzerNamespaceStatus.new(
          analyzer_type: type,
          namespace_id: group.id,
          updated_at: Time.current)
      end

      statuses
    end
  end
end
