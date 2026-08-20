<script setup>
import { computed, nextTick, onMounted, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import BackButton from 'dashboard/components/widgets/BackButton.vue';

defineProps({
  headerTitle: {
    required: true,
    type: String,
  },
  headerDescription: {
    type: String,
    default: '',
  },
  hasBackButton: {
    type: Boolean,
    default: false,
  },
});

const route = useRoute();
const { t } = useI18n();

const reportNavAriaLabel = computed(() => t('SIDEBAR.REPORTS'));
const accountId = computed(() => route.params.accountId);
const reportNavItemRefs = new Map();

const reportNavItems = computed(() => [
  {
    label: t('SIDEBAR.REPORTS_OVERVIEW'),
    icon: 'i-lucide-layout-dashboard',
    routeName: 'account_overview_reports',
  },
  {
    label: t('SIDEBAR.REPORTS_CONVERSATION'),
    icon: 'i-lucide-messages-square',
    routeName: 'conversation_reports',
  },
  {
    label: t('SIDEBAR.REPORTS_AGENT'),
    icon: 'i-lucide-headphones',
    routeName: 'agent_reports_index',
    activeRoutes: ['agent_reports', 'agent_reports_show'],
  },
  {
    label: t('SIDEBAR.REPORTS_LABEL'),
    icon: 'i-lucide-tags',
    routeName: 'label_reports_index',
    activeRoutes: ['label_reports', 'label_reports_show'],
  },
  {
    label: t('SIDEBAR.REPORTS_INBOX'),
    icon: 'i-lucide-inbox',
    routeName: 'inbox_reports_index',
    activeRoutes: ['inbox_reports', 'inbox_reports_show'],
  },
  {
    label: t('SIDEBAR.REPORTS_TEAM'),
    icon: 'i-lucide-users',
    routeName: 'team_reports_index',
    activeRoutes: ['team_reports', 'team_reports_show'],
  },
  {
    label: t('SIDEBAR.CSAT'),
    icon: 'i-lucide-star',
    routeName: 'csat_reports',
  },
  {
    label: 'SLA',
    icon: 'i-lucide-clock',
    routeName: 'sla_reports',
  },
  {
    label: 'Bot',
    icon: 'i-lucide-bot',
    routeName: 'bot_reports',
  },
]);

const isActiveReport = item => {
  return (
    route.name === item.routeName || item.activeRoutes?.includes(route.name)
  );
};

const activeReportItem = computed(() =>
  reportNavItems.value.find(item => isActiveReport(item))
);

const setReportNavItemRef = (element, routeName) => {
  if (element) {
    reportNavItemRefs.set(routeName, element);
  } else {
    reportNavItemRefs.delete(routeName);
  }
};

const scrollActiveReportIntoView = () => {
  nextTick(() => {
    const activeRouteName = activeReportItem.value?.routeName;
    const activeElement =
      reportNavItemRefs.get(activeRouteName)?.$el ||
      reportNavItemRefs.get(activeRouteName);
    activeElement?.scrollIntoView({
      block: 'nearest',
      inline: 'center',
      behavior: 'smooth',
    });
  });
};

watch(() => route.name, scrollActiveReportIntoView);
onMounted(scrollActiveReportIntoView);
</script>

<template>
  <section class="tic-report-header flex flex-col gap-1 pt-10 pb-5">
    <div v-if="hasBackButton">
      <BackButton compact />
    </div>
    <div class="flex justify-between w-full gap-5">
      <div class="flex flex-col gap-2">
        <div>
          <span class="text-xl font-medium text-n-slate-12">
            {{ headerTitle }}
          </span>
          <p v-if="headerDescription" class="text-n-slate-12 mt-2">
            {{ headerDescription }}
          </p>
        </div>
      </div>
      <div class="flex-shrink-0">
        <slot />
      </div>
    </div>
    <nav class="tic-report-nav" :aria-label="reportNavAriaLabel">
      <RouterLink
        v-for="item in reportNavItems"
        :key="item.routeName"
        :ref="element => setReportNavItemRef(element, item.routeName)"
        :to="{ name: item.routeName, params: { accountId } }"
        class="tic-report-nav__item"
        :class="{ 'is-active': isActiveReport(item) }"
      >
        <span :class="item.icon" class="size-4" />
        <span>{{ item.label }}</span>
      </RouterLink>
    </nav>
  </section>
</template>

<style scoped lang="scss">
.tic-report-nav {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 0.5rem;
  width: 100%;
  margin-top: 1.5rem;
  padding: 0.65rem;
  overflow: visible;
  border: 1px solid rgba(148, 234, 255, 0.16);
  border-radius: 1.25rem;
  background: rgba(9, 16, 31, 0.5);
}

.tic-report-nav__item {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex: 1 1 9.5rem;
  gap: 0.45rem;
  max-width: 15rem;
  min-height: 2.5rem;
  padding: 0 0.9rem;
  border: 1px solid transparent;
  border-radius: 0.8rem;
  color: rgba(191, 219, 254, 0.86);
  font-size: 0.875rem;
  font-weight: 700;
  text-decoration: none;
  white-space: nowrap;
  transition:
    background 0.18s ease,
    border-color 0.18s ease,
    color 0.18s ease;

  &:hover,
  &.is-active {
    border-color: rgba(38, 217, 247, 0.25);
    background: rgba(255, 255, 255, 0.08);
    color: #26d9f7;
  }
}

:global(body:not(.dark)) {
  .tic-report-nav {
    border-color: rgba(15, 23, 42, 0.08);
    background: #ffffff;
    box-shadow: none;
  }

  .tic-report-nav__item {
    color: #111827;

    &:hover,
    &.is-active {
      border-color: rgba(14, 165, 233, 0.24);
      background: rgba(38, 217, 247, 0.1);
      color: #0284c7;
      box-shadow: none;
    }
  }
}

@media screen and (max-width: 768px) {
  .tic-report-nav {
    flex-wrap: nowrap;
    overflow-x: auto;
    scroll-padding-inline: 0.65rem;
    scrollbar-width: none;

    &::-webkit-scrollbar {
      display: none;
    }
  }

  .tic-report-nav__item {
    flex: 0 0 auto;
    max-width: none;
  }
}
</style>
