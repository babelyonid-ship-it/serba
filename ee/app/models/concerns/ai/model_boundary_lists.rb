# frozen_string_literal: true

module Ai
  module ModelBoundaryLists
    extend ActiveSupport::Concern

    MAX_LIST_ENTRIES = 100
    # The same cap as a blocked model's base_model (ai_model_boundary_blocked_models.json).
    MAX_ENTRY_LENGTH = 255
    COUNTRY_FORMAT = /\A[A-Z]{2}\z/
    BLOCKED_MODELS_MAX_BYTES = 64.kilobytes

    included do
      before_validation :normalize_lists

      validates :excluded_developer_countries, :blocked_families, :blocked_providers,
        length: { maximum: MAX_LIST_ENTRIES, message: N_('is too long (maximum is %{count} entries)') }
      validates :blocked_models,
        json_schema: { filename: 'ai_model_boundary_blocked_models', size_limit: BLOCKED_MODELS_MAX_BYTES }
      validate :blocked_models_fit_the_column
      validate :excluded_developer_countries_are_country_codes
      validate :list_entries_are_present
      validate :list_entries_fit
    end

    def replace_lists(excluded_developer_countries:, blocked_families:, blocked_providers:, blocked_models:)
      self.excluded_developer_countries = excluded_developer_countries
      self.blocked_families = blocked_families
      self.blocked_providers = blocked_providers
      self.blocked_models = blocked_models
      self.policy_version += 1
      save
    end

    private

    def normalize_lists
      self.excluded_developer_countries = excluded_developer_countries.map { |c| c.to_s.strip.upcase }.uniq
      self.blocked_families = blocked_families.map { |f| f.to_s.strip }.uniq
      self.blocked_providers = blocked_providers.map { |p| p.to_s.strip }.uniq
      self.blocked_models = blocked_models
        .map { |block| block.is_a?(Hash) ? block.merge('base_model' => block['base_model'].to_s.strip) : block }
        .uniq { |block| block['base_model'] }
    end

    def excluded_developer_countries_are_country_codes
      invalid = excluded_developer_countries.grep_v(COUNTRY_FORMAT)
      return if invalid.empty?

      message = s_('ModelBoundary|Excluded developer countries must be two-letter country codes: %{codes}')
      errors.add(:base, format(message, codes: invalid.join(', ')))
    end

    def list_entries_are_present
      return unless [blocked_families, blocked_providers].any? { |list| list.any?(&:blank?) }

      errors.add(:base, s_('ModelBoundary|Blocked families and providers cannot contain blank entries'))
    end

    def list_entries_fit
      return if (blocked_families + blocked_providers).all? { |entry| entry.length <= MAX_ENTRY_LENGTH }

      errors.add(:base, format(s_('ModelBoundary|Blocked families and providers must be %{max} characters or fewer'),
        max: MAX_ENTRY_LENGTH))
    end

    # @note The check constraint measures the column's jsonb text, which puts a space after every ':' and ','. The
    #   schema's size_limit measures compact JSON, so a list just under it could pass and then fail the constraint.
    def blocked_models_fit_the_column
      return if jsonb_text_bytesize(blocked_models) <= BLOCKED_MODELS_MAX_BYTES

      message = format(_('is too large. Maximum size allowed is %{size}'),
        size: ActiveSupport::NumberHelper.number_to_human_size(BLOCKED_MODELS_MAX_BYTES))
      errors.add(:blocked_models, message) unless errors.added?(:blocked_models, message)
    end

    def jsonb_text_bytesize(value)
      ::Gitlab::Json.dump(value).bytesize + jsonb_separators(value)
    end

    def jsonb_separators(value)
      case value
      when Hash then ((2 * value.size) - 1).clamp(0..) + value.values.sum { |item| jsonb_separators(item) }
      when Array then (value.size - 1).clamp(0..) + value.sum { |item| jsonb_separators(item) }
      else 0
      end
    end
  end
end
