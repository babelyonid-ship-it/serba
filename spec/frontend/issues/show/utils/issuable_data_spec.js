import { issuableInitialDataById, isLegacyIssueType } from '~/issues/show/utils/issuable_data';

describe('issuableInitialDataById', () => {
  beforeEach(() => {
    // Clear the document body before each test
    document.body.innerHTML = '';
  });

  describe('when element is not found', () => {
    it('returns null', () => {
      expect(issuableInitialDataById('non-existent')).toBeNull();
    });
  });

  describe('when dataset.initial is not present', () => {
    beforeEach(() => {
      document.body.innerHTML = '<div id="test-element"></div>';
    });

    it('returns null', () => {
      expect(issuableInitialDataById('test-element')).toBeNull();
    });
  });

  describe('when valid data is present', () => {
    let testData;

    beforeEach(() => {
      testData = { foo: 'bar' };
      document.body.innerHTML = `<div id="test-element" data-initial='${JSON.stringify(testData)}'></div>`;
    });

    it('returns parsed JSON data', () => {
      expect(issuableInitialDataById('test-element')).toEqual(testData);
    });
  });

  describe('when JSON parsing fails', () => {
    beforeEach(() => {
      document.body.innerHTML = '<div id="test-element" data-initial="invalid-json"></div>';
    });

    it('returns null', () => {
      expect(issuableInitialDataById('test-element')).toBeNull();
    });
  });
});

describe('isLegacyIssueType', () => {
  it('returns true for incident type', () => {
    const incidentData = { isIncidentManagement: true };
    expect(isLegacyIssueType(incidentData)).toBe(true);
  });

  it('returns true for service desk issue', () => {
    const serviceDeskData = { isServiceDesk: true };
    expect(isLegacyIssueType(serviceDeskData)).toBe(true);
  });

  describe('when both false', () => {
    let regularIssueData;

    beforeEach(() => {
      regularIssueData = {
        isIncidentManagement: false,
        isServiceDesk: false,
      };
    });

    it('returns false', () => {
      expect(isLegacyIssueType(regularIssueData)).toBe(false);
    });
  });

  describe('when non-existent', () => {
    let regularIssueData;

    beforeEach(() => {
      regularIssueData = {};
    });

    it('returns undefined', () => {
      expect(isLegacyIssueType(regularIssueData)).toBe(undefined);
    });
  });
});
