import { s__ } from '~/locale';
import {
  PIPELINE_EVENT_TYPE_MERGE_REQUEST,
  PIPELINE_EVENT_TYPE_MERGE_TRAIN,
  PIPELINE_EVENT_TYPE_MERGED_RESULT,
  PIPELINE_EVENT_TYPE_MAP,
} from '../../constants';

// Keyed by `Pipeline.type`. Other types have no event type name.
export const EVENT_TYPES = {
  merge_train: {
    name: s__('Pipeline|Merge train pipeline'),
    popover: PIPELINE_EVENT_TYPE_MAP[PIPELINE_EVENT_TYPE_MERGE_TRAIN],
  },
  merged_result: {
    name: s__('Pipeline|Merged results pipeline'),
    popover: PIPELINE_EVENT_TYPE_MAP[PIPELINE_EVENT_TYPE_MERGED_RESULT],
  },
  merge_request: {
    name: s__('Pipeline|Merge request pipeline'),
    popover: PIPELINE_EVENT_TYPE_MAP[PIPELINE_EVENT_TYPE_MERGE_REQUEST],
  },
};
