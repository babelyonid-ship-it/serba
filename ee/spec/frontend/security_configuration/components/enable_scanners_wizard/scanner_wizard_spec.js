import Vue from 'vue';
import VueRouter from 'vue-router';
import { createRoutes } from 'ee/security_configuration/routes';
import { scannerWizard } from 'ee/security_configuration/components/enable_scanners_wizard/scanner_wizard';
import WhatsNext from 'ee/security_configuration/components/enable_scanners_wizard/whats_next.vue';
import { ROUTE_CONFIRMATION } from 'ee/security_configuration/components/enable_scanners_wizard/constants';
import { mockScanner, mockScanner2 } from '../scan_profiles/mock_data';

Vue.use(VueRouter);

describe('scannerWizard', () => {
  describe('confirmation route', () => {
    it('passes the scanner wizard cards', async () => {
      const router = new VueRouter({ routes: createRoutes() });
      await router.push({ name: ROUTE_CONFIRMATION });

      expect(router.currentRoute.matched[1].props.default).toEqual({
        whatsNext: WhatsNext,
        whatsNextProps: { scannerWizard: true },
      });
    });
  });

  describe('attach mode project counts', () => {
    const otherSecretProfile = {
      ...mockScanner,
      id: 'gid://gitlab/Security::ScanProfile/3',
      projectCountInNamespace: 4,
    };
    const otherSastProfile = {
      ...mockScanner2,
      id: 'gid://gitlab/Security::ScanProfile/4',
      projectCountInNamespace: 6,
    };

    const buildCounts = ({
      securityPostureCounters = { total: 10 },
      analyzerStatuses = [
        { analyzerType: 'SECRET_DETECTION_PIPELINE_BASED', notConfigured: 3 },
        { analyzerType: 'SAST', notConfigured: 5 },
      ],
      availableScanners = [
        { ...mockScanner, projectCountInNamespace: 1 },
        otherSecretProfile,
        mockScanner2,
        otherSastProfile,
      ],
    } = {}) =>
      scannerWizard.buildAttachModeProjectCounts({
        securityPostureCounters,
        analyzerStatuses,
        availableScanners,
        selectedProfiles: [mockScanner, mockScanner2],
      });

    it("return each scanner's count per mode", () => {
      expect(buildCounts()).toEqual({
        SET: [
          { label: 'SD', count: 10, isEstimate: false },
          { label: 'SAST', count: 10, isEstimate: false },
        ],
        FILL_SCAN_GAPS: [
          { label: 'SD', count: 3, isEstimate: true },
          { label: 'SAST', count: 5, isEstimate: true },
        ],
        REPLACE: [
          { label: 'SD', count: 4, isEstimate: false },
          { label: 'SAST', count: 6, isEstimate: false },
        ],
      });
    });

    it('return null for a count whose source is missing', () => {
      const counts = buildCounts({
        securityPostureCounters: {},
        analyzerStatuses: [{ analyzerType: 'SAST', notConfigured: 5 }],
        availableScanners: [mockScanner, otherSecretProfile, mockScanner2, otherSastProfile],
      });

      expect(counts.SET.map(({ count }) => count)).toEqual([null, null]);
      expect(counts.FILL_SCAN_GAPS.map(({ count }) => count)).toEqual([null, 5]);
      expect(counts.REPLACE.map(({ count }) => count)).toEqual([4, 6]);
    });

    it('read Secret Detection gaps from pipeline status', () => {
      const counts = buildCounts({
        analyzerStatuses: [
          { analyzerType: 'SECRET_DETECTION', notConfigured: 3 },
          { analyzerType: 'SECRET_DETECTION_PIPELINE_BASED', notConfigured: 7 },
          { analyzerType: 'SAST', notConfigured: 5 },
        ],
      });

      expect(counts.FILL_SCAN_GAPS.map(({ count }) => count)).toEqual([7, 5]);
    });

    it('read Skill Analyzer gaps from the SKILL_ANALYZER analyzer status', () => {
      const skillAnalyzerProfile = {
        ...mockScanner2,
        id: 'gid://gitlab/Security::ScanProfile/5',
        scanType: 'SKILL_ANALYZER',
      };
      const counts = scannerWizard.buildAttachModeProjectCounts({
        securityPostureCounters: { total: 10 },
        analyzerStatuses: [{ analyzerType: 'SKILL_ANALYZER', notConfigured: 8 }],
        availableScanners: [skillAnalyzerProfile],
        selectedProfiles: [skillAnalyzerProfile],
      });

      expect(counts.FILL_SCAN_GAPS.map(({ count }) => count)).toEqual([8]);
    });

    it('return null for a Skill Analyzer scanner without an analyzer status', () => {
      const skillAnalyzerProfile = {
        ...mockScanner2,
        id: 'gid://gitlab/Security::ScanProfile/5',
        scanType: 'SKILL_ANALYZER',
      };
      const counts = scannerWizard.buildAttachModeProjectCounts({
        securityPostureCounters: { total: 10 },
        analyzerStatuses: [],
        availableScanners: [skillAnalyzerProfile],
        selectedProfiles: [skillAnalyzerProfile],
      });

      expect(counts.FILL_SCAN_GAPS.map(({ count }) => count)).toEqual([null]);
    });

    it('return the total for a missing pipeline row', () => {
      const counts = buildCounts({ analyzerStatuses: [] });

      expect(counts.FILL_SCAN_GAPS.map(({ count }) => count)).toEqual([10, null]);
    });

    it('return null for Replace on an unknown count', () => {
      const counts = buildCounts({
        availableScanners: [mockScanner, { ...otherSecretProfile, projectCountInNamespace: null }],
      });

      expect(counts.REPLACE.map(({ count }) => count)).toEqual([null, 0]);
    });
  });
});
