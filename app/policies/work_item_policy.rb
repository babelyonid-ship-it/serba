# frozen_string_literal: true

class WorkItemPolicy < IssuePolicy
  condition(:can_report_spam) do
    @subject.submittable_as_spam_by?(@user)
  end

  rule { can?(:admin_issue) }.enable :admin_work_item
  rule { can?(:delete_issue) }.enable :delete_work_item

  rule { can?(:update_issue) }.enable :update_work_item

  rule { can?(:set_issue_metadata) }.enable :set_work_item_metadata

  rule { can?(:read_issue) }.enable :read_work_item
  # because IssuePolicy delegates to ProjectPolicy and
  # :read_work_item is enabled in ProjectPolicy too, we
  # need to make sure we also prevent this rule if read_issue
  # is prevented
  rule { ~can?(:read_issue) }.prevent :read_work_item

  rule { (is_container_member & can?(:read_work_item)) | admin }.enable :update_work_item_hierarchy
  # Bots such as the support bot get a role level without membership, so the role
  # grant alone would let them link.
  rule { ~can?(:read_work_item) | (~admin & ~is_container_member) }.policy do
    prevent :create_work_item_link
    prevent :delete_work_item_link
  end

  # Kept while the UI, the adminWorkItemLink API fields and the link services still read it.
  # Removal: https://gitlab.com/gitlab-org/gitlab/-/work_items/565588
  rule { can?(:create_work_item_link) & can?(:delete_work_item_link) }.enable :admin_work_item_link

  rule { can?(:admin_work_item) & supports_move_and_clone }.policy do
    enable :move_work_item
    enable :clone_work_item
  end

  rule { is_incident & ~can?(:_update_incident_work_item) }.policy do
    prevent :update_work_item
    prevent :admin_work_item
    prevent :admin_work_item_link
    prevent :create_work_item_link
    prevent :delete_work_item_link
    prevent :update_work_item_hierarchy
  end

  rule { is_incident & ~can?(:_delete_incident_work_item) }.policy do
    prevent :delete_work_item
  end

  rule { can_report_spam }.enable :report_spam

  rule { ~work_item_type_available }.prevent_all
end

WorkItemPolicy.prepend_mod
