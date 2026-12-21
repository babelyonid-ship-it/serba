import initDependencyFirewallDashboard from 'ee/dependency_firewall';
import { initDependencyFirewallEntry } from 'ee/dependency_firewall/entry';

initDependencyFirewallDashboard(document.getElementById('js-dependency-firewall-dashboard'));
initDependencyFirewallEntry(document.getElementById('js-dependency-firewall-entry'));
