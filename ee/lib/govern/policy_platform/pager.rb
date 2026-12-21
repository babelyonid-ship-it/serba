# frozen_string_literal: true

module Govern
  module PolicyPlatform
    # Reads every page of a policy list, bounded so that a service which keeps
    # returning a page token cannot hold the caller in a loop.
    module Pager
      MAX_PAGES = 20
      MAX_OWNER_SLICES = 50

      TooManyPages = Class.new(Error)
      TooManyOwners = Class.new(Error)

      # @raise [TooManyPages] when more than MAX_PAGES pages match
      # @raise [EngineError] when the service hands back a page token it already gave
      def self.list_policies(client, **filter)
        policies = []
        page_tokens = Set.new
        page_token = nil

        MAX_PAGES.times do
          page = client.list_policies(**filter, page_size: Limits::MAX_PAGE_SIZE, page_token: page_token)
          policies.concat(page.items)
          return policies unless page.next_page?

          page_token = page.next_page_token
          raise EngineError, 'policy-platform repeated a page token' unless page_tokens.add?(page_token)
        end

        raise TooManyPages, "more than #{MAX_PAGES} pages of policies match"
      end

      # @raise [TooManyOwners] when the owners need more than MAX_OWNER_SLICES lookups
      # @note policy-platform caps the owners of one lookup, so they are read in slices, and
      #   every slice lists the organization's own again. No owners lists nothing: an empty
      #   list would mean every policy in the organization.
      def self.list_owned_policies(client, owner_namespace_ids:, **filter)
        owner_slices(owner_namespace_ids).each_with_object({}) do |slice, policies|
          list_policies(client, owner_namespace_ids: slice, **filter).each { |policy| policies[policy.name] ||= policy }
        end.values
      end

      # @raise [TooManyOwners] when the owners need more than MAX_OWNER_SLICES lookups
      # @note Reads one policy per slice and stops at the first slice that has one.
      def self.any_owned_policy?(client, owner_namespace_ids:, **filter)
        owner_slices(owner_namespace_ids).any? do |slice|
          client.list_policies(owner_namespace_ids: slice, **filter, page_size: 1).items.any?
        end
      end

      def self.owner_slices(owner_namespace_ids)
        owner_namespace_ids = owner_namespace_ids.uniq
        max_owners = MAX_OWNER_SLICES * Limits::MAX_OWNER_NAMESPACE_IDS
        raise TooManyOwners, "more than #{max_owners} owners to list" if owner_namespace_ids.size > max_owners

        owner_namespace_ids.each_slice(Limits::MAX_OWNER_NAMESPACE_IDS)
      end
      private_class_method :owner_slices
    end
  end
end
