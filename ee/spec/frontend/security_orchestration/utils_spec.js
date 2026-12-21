/* eslint-disable no-underscore-dangle */
import {
  POLICY_TYPE_COMPONENT_OPTIONS,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import { getPolicyType, removeUnnecessaryDashes } from 'ee/security_orchestration/utils';
import {
  mockProjectScanExecutionPolicy,
  mockProjectScanExecutionPolicyList,
} from './mocks/mock_scan_execution_policy_data';

describe('getPolicyType', () => {
  describe.each`
    typeName                                     | field             | output                                               | useLegacy
    ${''}                                        | ${undefined}      | ${undefined}                                         | ${true}
    ${'UnknownPolicyType'}                       | ${undefined}      | ${undefined}                                         | ${true}
    ${mockProjectScanExecutionPolicy.__typename} | ${undefined}      | ${POLICY_TYPE_COMPONENT_OPTIONS.scanExecution.value} | ${true}
    ${mockProjectScanExecutionPolicy.__typename} | ${'urlParameter'} | ${SCAN_EXECUTION_POLICY_TYPE}                        | ${true}
    ${mockProjectScanExecutionPolicyList.type}   | ${'urlParameter'} | ${SCAN_EXECUTION_POLICY_TYPE}                        | ${false}
  `(
    'when used on typeName: $typeName and field: $field',
    ({ typeName, field, output, useLegacy }) => {
      it('returns the expected policy type', () => {
        expect(getPolicyType(typeName, field, useLegacy)).toBe(output);
      });
    },
  );
});

describe('removeUnnecessaryDashes', () => {
  describe.each`
    input          | output
    ${'---\none'}  | ${'one'}
    ${'two'}       | ${'two'}
    ${'--\nthree'} | ${'--\nthree'}
    ${'four---\n'} | ${'four'}
  `('when used on $input', ({ input, output }) => {
    it('removes the unnecessary dashes', () => {
      expect(removeUnnecessaryDashes(input)).toBe(output);
    });
  });
});
