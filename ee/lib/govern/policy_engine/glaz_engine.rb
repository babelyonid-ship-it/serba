# frozen_string_literal: true

module Govern
  module PolicyEngine
    # GLAZ takes only UUIDv7 ids, so Integer Policy Store ids are derived on the way in and
    # restored on the way out. GLAZ holds no credential, so a fetch carries a minted token.
    class GlazEngine
      # A zero timestamp, so a derived id never equals a platform UUID, which carries its creation time.
      DERIVED_ID_FORMAT = '00000000-0000-7000-8000-%012x'
      MAX_DERIVED_ID = (16**12) - 1

      def initialize(organization)
        @organization = organization
      end

      def evaluate(policies: nil, **arguments)
        decide(policies) { |source| engine.evaluate(**arguments, **source) }
      end

      def evaluate_dry_run(policies: nil, **arguments)
        decide(policies) { |source| engine.evaluate_dry_run(**arguments, **source) }
      end

      def list_policies(policies: nil, **arguments)
        ids = caller_ids_by_engine_id(policies)
        response = engine.list_policies(**arguments, **source(policies))

        { policies: response[:policies].map { |row| row.merge(policy_id: caller_id(ids, row[:policy_id])) } }
      end

      private

      attr_reader :organization

      def decide(policies)
        ids = caller_ids_by_engine_id(policies)
        response = yield source(policies)
        # The callers own the check that the engine answered with decisions.
        return response unless response.is_a?(Hash) && response[:decisions].is_a?(Array)

        response.merge(
          decisions: response[:decisions].map do |decision|
            decision.merge(policy_id: caller_id(ids, decision[:policy_id]))
          end,
          undecided_policy_ids: response[:undecided_policy_ids].to_a.map { |id| caller_id(ids, id) }
        )
      end

      def source(policies)
        return { store_authorization: store_authorization } if policies.nil?

        { policies: policies.map { |policy| engine_payload(policy) } }
      end

      # @note Only Policy Store policies need it: their Integer ids go to GLAZ as derived UUIDs.
      # @todo Remove with the id derivation: https://gitlab.com/gitlab-org/gitlab/-/work_items/647498
      def caller_ids_by_engine_id(policies)
        policies.to_a.to_h { |policy| [engine_id(policy[:id]), policy[:id]] }
      end

      def engine_payload(policy)
        policy.merge(
          id: engine_id(policy[:id]),
          organization_id: policy[:organization_id] == organization.id ? organization.uuid : policy[:organization_id]
        )
      end

      def engine_id(id)
        return id unless id.is_a?(Integer)
        raise ArgumentError, "policy id #{id} is out of the derivable range" unless id.between?(0, MAX_DERIVED_ID)

        format(DERIVED_ID_FORMAT, id)
      end

      def caller_id(ids, engine_id)
        ids.fetch(engine_id, engine_id)
      end

      # @raise [::Govern::PolicyPlatform::Token::Error] the token could not be minted
      def store_authorization
        return unless engine.endpoint

        "Bearer #{::Govern::PolicyPlatform::Token.for_fetch(organization: organization)}"
      end

      def engine
        ::Gitlab::Glaz.govern_policy_engine
      end
    end
  end
end
