# frozen_string_literal: true

module MergeRequests
  module RiskAssessmentPayloads
    extend ActiveSupport::Concern
    include Gitlab::Utils::StrongMemoize

    SCHEMA_VERSIONS = [1].freeze
    MAX_REASON_BYTES = 500

    included do
      validates :schema_version,
        inclusion: { in: SCHEMA_VERSIONS }
      validates :criteria, :results,
        length: { maximum: ::Gitlab::Duo::RiskAssessment::PayloadCodec::MAX_ENCODED_BYTES }
      validate :validate_payloads_decodable
      validates :criteria_data,
        json_schema: {
          filename: 'merge_requests_risk_assessment_criteria_v1',
          size_limit: ::Gitlab::Duo::RiskAssessment::PayloadCodec::MAX_DECODED_BYTES
        },
        if: -> { schema_version == 1 && criteria && errors.exclude?(:criteria) }
      validates :results_data,
        json_schema: {
          filename: 'merge_requests_risk_assessment_results_v1',
          size_limit: ::Gitlab::Duo::RiskAssessment::PayloadCodec::MAX_DECODED_BYTES
        },
        if: -> { schema_version == 1 && results && errors.exclude?(:results) }
      validate :validate_results_content, if: -> { schema_version == 1 && criteria && results }
    end

    def criteria_data
      decode_payload(:criteria_data, criteria)
    end

    def criteria_data=(value)
      self.criteria = encode_payload(value)
    end

    def results_data
      decode_payload(:results_data, results)
    end

    def results_data=(value)
      self.results = encode_payload(value)
    end

    private

    def decode_payload(name, data)
      return if data.nil?

      strong_memoize_with(name, data) { ::Gitlab::Duo::RiskAssessment::PayloadCodec.decode(data) }
    end

    def encode_payload(value)
      ::Gitlab::Duo::RiskAssessment::PayloadCodec.encode(value) unless value.nil?
    end

    def validate_payloads_decodable
      %i[criteria results].each do |attribute|
        public_send(:"#{attribute}_data") # rubocop:disable GitlabSecurity/PublicSend -- fixed list of attributes
      rescue ::Gitlab::Duo::RiskAssessment::PayloadCodec::DecodeError
        errors.add(attribute, :invalid)
      end
    end

    def validate_results_content
      return if %i[criteria results criteria_data results_data].any? { |attribute| errors.include?(attribute) }

      area_indexes = results_data.map(&:first)
      areas_count = criteria_data.last.size

      if area_indexes.uniq.size != area_indexes.size || area_indexes.any? { |index| index >= areas_count }
        errors.add(:base, _('Results must refer to each area of the criteria at most once.'))
      end

      return unless results_data.any? { |result| result.last.bytesize > MAX_REASON_BYTES }

      errors.add(:base, format(_('Reasons must be %{limit} bytes or fewer.'), limit: MAX_REASON_BYTES))
    end
  end
end
