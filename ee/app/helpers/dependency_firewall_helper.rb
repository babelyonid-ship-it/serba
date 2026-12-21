# frozen_string_literal: true

module DependencyFirewallHelper
  def dependency_firewall_dashboard_data(container)
    root = container.root_ancestor

    {
      namespace_type: container.is_a?(Project) ? 'project' : 'group',
      full_path: container.full_path,
      new_policy_path: dependency_firewall_new_policy_path(container),
      disable_new_policy: (!can_create_or_modify_security_policy?(container)).to_s,
      package_rules_enabled: ::Security::DependencyFirewall::Availability.package_version_rules_enabled?(container).to_s,
      root_group_name: (root.name if root.is_a?(Group)),
      enforcement_settings_path: dependency_firewall_enforcement_settings_path(root)
    }
  end

  private

  def dependency_firewall_enforcement_settings_path(root)
    return unless root.is_a?(Group) && can?(current_user, :update_dependency_firewall_setting, root)

    group_settings_secure_path(root, anchor: 'js-dependency-firewall-settings')
  end

  def dependency_firewall_new_policy_path(container)
    if container.is_a?(Project)
      new_project_security_policy_path(container, type: 'dependency_firewall_policy',
        continue: { to: project_security_dependency_firewall_path(container) })
    else
      new_group_security_policy_path(container, type: 'dependency_firewall_policy',
        continue: { to: group_security_dependency_firewall_path(container) })
    end
  end
end
