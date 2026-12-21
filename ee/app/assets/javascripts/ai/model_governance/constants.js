import { s__ } from '~/locale';

export const RULE_FAMILY = 'boundary.family';
export const RULE_MODEL = 'boundary.model';
export const RULE_PROVENANCE = 'boundary.provenance';
export const RULE_PROVIDER = 'boundary.provider';

export const STATUS_ALLOWED = 'ALLOWED';
export const STATUS_BLOCKED = 'BLOCKED';

export const REASONS = [
  { value: 'COST', text: s__('ModelBoundary|Cost') },
  { value: 'NO_ZDR', text: s__('ModelBoundary|No zero data retention') },
  { value: 'OTHER', text: s__('ModelBoundary|Other') },
];
