<script>
import { GlSegmentedControl } from '@gitlab/ui';
import { s__ } from '~/locale';
import { glSlotsMixin } from '~/lib/utils/vue3compat/gl_slots_mixin';
import ImageViewer from '../../content_viewer/viewers/image_viewer.vue';
import { diffModes, imageViewMode } from '../constants';
import OnionSkinViewer from './image_diff/onion_skin_viewer.vue';
import SwipeViewer from './image_diff/swipe_viewer.vue';
import TwoUpViewer from './image_diff/two_up_viewer.vue';

export default {
  name: 'ImageDiffViewer',
  components: {
    GlSegmentedControl,
    ImageViewer,
  },
  mixins: [glSlotsMixin],
  props: {
    diffMode: {
      type: String,
      required: true,
    },
    newPath: {
      type: String,
      required: false,
      default: null,
    },
    oldPath: {
      type: String,
      required: false,
      default: null,
    },
    newSize: {
      type: Number,
      required: false,
      default: 0,
    },
    oldSize: {
      type: Number,
      required: false,
      default: 0,
    },
    encodePath: {
      type: Boolean,
      required: false,
      default: true,
    },
  },
  data() {
    return {
      mode: imageViewMode.twoup,
    };
  },
  computed: {
    imageViewComponent() {
      switch (this.mode) {
        case imageViewMode.twoup:
          return TwoUpViewer;
        case imageViewMode.swipe:
          return SwipeViewer;
        case imageViewMode.onion:
          return OnionSkinViewer;
        default:
          return undefined;
      }
    },
    isNew() {
      return this.diffMode === diffModes.new;
    },
    isRenamed() {
      return this.diffMode === diffModes.renamed;
    },
    imagePath() {
      return this.isNew || this.isRenamed ? this.newPath : this.oldPath;
    },
    viewModeOptions() {
      return this.$options.viewModes.map(({ mode, label }) => ({
        value: mode,
        text: label,
        props: { 'aria-pressed': String(this.mode === mode), 'data-testid': 'image-view-mode' },
      }));
    },
  },
  methods: {
    changeMode(newMode) {
      this.mode = newMode;
    },
  },
  diffModes,
  viewModes: [
    { mode: imageViewMode.twoup, label: s__('ImageDiffViewer|2-up') },
    { mode: imageViewMode.swipe, label: s__('ImageDiffViewer|Swipe') },
    { mode: imageViewMode.onion, label: s__('ImageDiffViewer|Onion skin') },
  ],
};
</script>

<template>
  <div class="diff-file-container">
    <div v-if="diffMode === $options.diffModes.replaced" class="diff-viewer">
      <div class="image js-replaced-image">
        <component :is="imageViewComponent" v-bind="$props">
          <template
            v-if="glSlots()['image-overlay']"
            #image-overlay="{ width, height, renderedWidth, renderedHeight }"
          >
            <slot
              :width="width"
              :height="height"
              :rendered-width="renderedWidth"
              :rendered-height="renderedHeight"
              name="image-overlay"
            />
          </template>
        </component>
      </div>
      <div class="view-modes">
        <gl-segmented-control
          :value="mode"
          :options="viewModeOptions"
          :aria-label="s__('ImageDiffViewer|View mode')"
          @input="changeMode"
        />
      </div>
    </div>
    <div v-else class="diff-viewer">
      <div class="image">
        <image-viewer
          :path="imagePath"
          :file-size="isNew ? newSize : oldSize"
          :inner-css-classes="[
            'frame',
            {
              added: isNew,
              deleted: diffMode === $options.diffModes.deleted,
            },
          ]"
          :encode-path="encodePath"
        >
          <template
            v-if="isNew || isRenamed"
            #image-overlay="{ width, height, renderedWidth, renderedHeight }"
          >
            <slot
              :width="width"
              :height="height"
              :rendered-width="renderedWidth"
              :rendered-height="renderedHeight"
              name="image-overlay"
            />
          </template>
        </image-viewer>
      </div>
    </div>
  </div>
</template>
