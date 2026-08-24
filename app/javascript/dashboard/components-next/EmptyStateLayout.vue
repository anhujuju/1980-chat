<script setup>
import Policy from 'dashboard/components/policy.vue';

defineProps({
  title: {
    type: String,
    required: true,
  },
  subtitle: {
    type: String,
    required: true,
  },
  actionPerms: {
    type: Array,
    default: () => [],
  },
  showBackdrop: {
    type: Boolean,
    default: true,
  },
});
</script>

<template>
  <section
    class="relative flex flex-col items-center justify-center w-full h-full min-h-0 overflow-hidden"
  >
    <div
      class="relative flex w-full max-w-5xl min-h-64 mx-auto overflow-hidden h-full max-h-[28rem]"
    >
      <div
        v-if="showBackdrop"
        class="w-full h-full space-y-4 overflow-y-hidden opacity-50 pointer-events-none"
      >
        <slot name="empty-state-item" />
      </div>
      <div
        class="flex flex-col items-center w-full h-full"
        :class="
          showBackdrop
            ? 'absolute inset-x-0 bottom-0 justify-end pb-20 bg-gradient-to-t from-n-surface-1 from-25% to-transparent'
            : 'relative justify-center px-4 py-10'
        "
      >
        <div class="flex flex-col items-center justify-center gap-6 min-w-0">
          <div class="flex flex-col items-center justify-center gap-3">
            <h2
              class="text-2xl sm:text-3xl font-medium text-center text-n-slate-12"
            >
              {{ title }}
            </h2>
            <p
              v-if="subtitle"
              class="max-w-xl text-base text-center text-n-slate-11 tracking-[0.3px]"
            >
              {{ subtitle }}
            </p>
          </div>
          <Policy :permissions="actionPerms">
            <slot name="actions" />
          </Policy>
        </div>
      </div>
    </div>
  </section>
</template>
