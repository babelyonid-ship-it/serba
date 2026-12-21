import { DEFAULT_FEATURES, FEATURES, buildFeatures } from 'ee/security_orchestration/features';

describe('security_orchestration features', () => {
  describe('FEATURES', () => {
    it('declares the flags by their YAML definition name', () => {
      expect(FEATURES).toEqual([
        'dependency_firewall_access',
        'dependency_firewall_age_rule',
        'dependency_firewall_package_version',
        'security_policy_eligible_projects_dropdown',
      ]);
    });

    it('is frozen', () => {
      expect(Object.isFrozen(FEATURES)).toBe(true);
    });
  });

  describe('buildFeatures', () => {
    describe('with flags from the host', () => {
      const features = buildFeatures({
        dependencyFirewallAccess: true,
        dependencyFirewallAgeRule: false,
        securityPolicyEligibleProjectsDropdown: true,
        someUndeclaredFlag: true,
      });

      it('maps each declared flag to a boolean, reading false for a flag that is off or not provided', () => {
        expect(features).toEqual({
          dependency_firewall_access: true,
          dependency_firewall_age_rule: false,
          dependency_firewall_package_version: false,
          security_policy_eligible_projects_dropdown: true,
        });
      });

      it('omits flags the app does not declare', () => {
        expect(features).not.toHaveProperty('someUndeclaredFlag');
        expect(features).not.toHaveProperty('some_undeclared_flag');
      });

      it('returns a frozen record', () => {
        expect(Object.isFrozen(features)).toBe(true);
      });
    });

    it('reads every declared flag as false without host flags', () => {
      expect(buildFeatures()).toEqual({
        dependency_firewall_access: false,
        dependency_firewall_age_rule: false,
        dependency_firewall_package_version: false,
        security_policy_eligible_projects_dropdown: false,
      });
    });
  });

  describe('DEFAULT_FEATURES', () => {
    it('reads every declared flag as false', () => {
      expect(DEFAULT_FEATURES).toEqual({
        dependency_firewall_access: false,
        dependency_firewall_age_rule: false,
        dependency_firewall_package_version: false,
        security_policy_eligible_projects_dropdown: false,
      });
    });
  });
});
