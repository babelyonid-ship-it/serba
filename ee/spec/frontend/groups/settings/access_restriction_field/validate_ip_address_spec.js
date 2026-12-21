import validateRestrictedIpAddress from 'ee/groups/settings/access_restriction_field/validate_ip_address';

describe('validateRestrictedIpAddress', () => {
  describe('when the IP address is not valid', () => {
    it('returns an error message', () => {
      expect(validateRestrictedIpAddress('foo bar')).toBe('foo bar is an invalid IP address range');
    });
  });

  describe('when the IP address is valid', () => {
    it('returns an empty string', () => {
      expect(validateRestrictedIpAddress('192.168.0.0')).toBe('');
    });
  });
});
