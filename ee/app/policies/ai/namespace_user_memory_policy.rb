# frozen_string_literal: true

module Ai
  class NamespaceUserMemoryPolicy < BasePolicy
    condition(:own_memory) { @user&.id == @subject.user_id }

    # Ability also checks the service account of a composite identity. Like the user, it must
    # have access to the memory's group, and it may read only the memory of the user it acts for.
    condition(:service_account_acting_for_owner) do
      next false unless @user&.composite_ai_service_account?

      identity = ::Gitlab::Auth::Identity.new(@user)
      next false unless identity.linked? && identity.scoped_user.id == @subject.user_id

      can?(:read_group, @subject.namespace)
    end

    rule { own_memory | service_account_acting_for_owner }.policy do
      enable :read_ai_user_memory
    end
  end
end
