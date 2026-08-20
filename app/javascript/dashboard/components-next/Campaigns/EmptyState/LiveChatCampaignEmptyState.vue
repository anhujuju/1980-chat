<script setup>
import EmptyStateLayout from 'dashboard/components-next/EmptyStateLayout.vue';

defineProps({
  title: {
    type: String,
    default: '',
  },
  subtitle: {
    type: String,
    default: '',
  },
  showBackdrop: {
    type: Boolean,
    default: true,
  },
});
</script>

<template>
  <EmptyStateLayout
    :title="title"
    :subtitle="subtitle"
    :show-backdrop="showBackdrop"
  />
</template>
