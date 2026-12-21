# frozen_string_literal: true

module Ai
  class ProjectMemoryPolicy < ::BasePolicy
    delegate { @subject.project }

    condition(:own_memory) { @subject.user_id == @user&.id }

    # Ability also checks the service account of a composite identity. The delegation above gives it
    # access to the project, and this keeps it to the memory of the user it acts for.
    condition(:service_account_acting_for_author) do
      next false unless @user&.composite_ai_service_account?

      identity = ::Gitlab::Auth::Identity.new(@user)
      identity.linked? && identity.scoped_user.id == @subject.user_id
    end

    rule { ~(own_memory | service_account_acting_for_author) }.prevent :read_ai_project_memory
  end
end
