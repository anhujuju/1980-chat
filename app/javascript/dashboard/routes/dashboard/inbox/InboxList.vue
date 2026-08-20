<script setup>
import { computed, ref, watch, onMounted, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert, useTrack } from 'dashboard/composables';
import { useUISettings } from 'dashboard/composables/useUISettings';
import wootConstants from 'dashboard/constants/globals';
import { INBOX_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';

import InboxCard from 'dashboard/components-next/Inbox/InboxCard.vue';
import IntersectionObserver from 'dashboard/components/IntersectionObserver.vue';
import CmdBarConversationSnooze from 'dashboard/routes/dashboard/commands/CmdBarConversationSnooze.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();
const { uiSettings } = useUISettings();

const notificationList = ref(null);
const page = ref(1);
const status = ref('');
const type = ref('');
const sortOrder = ref(wootConstants.INBOX_SORT_BY.NEWEST);
const isInboxContextMenuOpen = ref(false);
const activeAssigneeTab = ref('mine');
const searchQuery = ref('');
const selectedViewFilter = ref('all');
const selectedChannelId = ref('');

const INBOX_SIDEBAR_COPY = computed(() => ({
  searchPlaceholder: t('CHAT_LIST.TIC_SIDEBAR.SEARCH_PLACEHOLDER'),
  callTitle: t('CHAT_LIST.TIC_SIDEBAR.VOICE_DIALER_TITLE'),
  mine: t('CHAT_LIST.ASSIGNEE_TYPE_TABS.me'),
  unassigned: t('CHAT_LIST.ASSIGNEE_TYPE_TABS.unassigned'),
  all: t('CHAT_LIST.ASSIGNEE_TYPE_TABS.all'),
  unattended: t('CHAT_LIST.TIC_SIDEBAR.VIEW_UNATTENDED'),
  mentions: t('CHAT_LIST.TIC_SIDEBAR.VIEW_MENTIONS'),
  channels: t('CHAT_LIST.TIC_SIDEBAR.CHANNELS'),
}));

const infiniteLoaderOptions = computed(() => ({
  root: notificationList.value,
  rootMargin: '100px 0px 100px 0px',
}));

const meta = useMapGetter('notifications/getMeta');
const uiFlags = useMapGetter('notifications/getUIFlags');
const records = useMapGetter('notifications/getFilteredNotificationsV4');
const inboxById = useMapGetter('inboxes/getInboxById');
const inboxesList = useMapGetter('inboxes/getInboxes');
const currentUser = useMapGetter('getCurrentUser');

const currentConversationId = computed(() => Number(route.params.id));

const inboxFilters = computed(() => ({
  page: page.value,
  status: status.value,
  type: type.value,
  sortOrder: sortOrder.value,
}));

const notifications = computed(() => {
  return records.value(inboxFilters.value);
});

const connectedInboxOptions = computed(() =>
  inboxesList.value
    .filter(inboxItem => inboxItem?.id && inboxItem?.name)
    .map(inboxItem => ({
      id: String(inboxItem.id),
      name: inboxItem.name,
    }))
);

const filteredNotifications = computed(() => {
  const normalizedSearch = searchQuery.value.trim().toLowerCase();

  return notifications.value.filter(notificationItem => {
    const actor = notificationItem.primaryActor || {};
    const sender = actor.meta?.sender || actor.meta?.contact || {};
    const inboxId = actor.inboxId || actor.inbox_id;
    const assigneeId = actor.assigneeId || actor.assignee_id;
    const notificationType =
      notificationItem.notificationType || notificationItem.notification_type;

    if (
      selectedChannelId.value &&
      String(inboxId) !== selectedChannelId.value
    ) {
      return false;
    }

    if (activeAssigneeTab.value === 'mine') {
      if (Number(assigneeId) !== Number(currentUser.value?.id)) return false;
    } else if (activeAssigneeTab.value === 'unassigned' && assigneeId) {
      return false;
    }

    if (selectedViewFilter.value === 'unattended' && assigneeId) {
      return false;
    }

    if (
      selectedViewFilter.value === 'mentions' &&
      !String(notificationType || '')
        .toLowerCase()
        .includes('mention')
    ) {
      return false;
    }

    if (!normalizedSearch) return true;

    const inboxName =
      inboxesList.value.find(
        inboxItem => Number(inboxItem.id) === Number(inboxId)
      )?.name || '';
    const haystack = [
      sender.name,
      sender.email,
      sender.phoneNumber,
      sender.phone_number,
      actor.name,
      actor.email,
      actor.displayId,
      actor.display_id,
      actor.lastActivityAt,
      inboxName,
      notificationItem.message,
      notificationItem.content,
      notificationType,
    ]
      .filter(Boolean)
      .join(' ')
      .toLowerCase();

    return haystack.includes(normalizedSearch);
  });
});

const showEndOfList = computed(() => {
  return uiFlags.value.isAllNotificationsLoaded && !uiFlags.value.isFetching;
});

const showEmptyState = computed(() => {
  return !uiFlags.value.isFetching && !filteredNotifications.value.length;
});

const stateInbox = inboxId => {
  return inboxById.value(inboxId);
};

const fetchNotifications = () => {
  page.value = 1;
  store.dispatch('notifications/clear');
  const filter = inboxFilters.value;
  store.dispatch('notifications/index', filter);
};

const scrollActiveIntoView = () => {
  const activeEl = notificationList.value?.querySelector('.inbox-card.active');
  activeEl?.scrollIntoView({ block: 'center', behavior: 'smooth' });
};

const redirectToInbox = () => {
  if (route.name === 'inbox_view') return;
  router.replace({ name: 'inbox_view' });
};

const loadMoreNotifications = () => {
  if (uiFlags.value.isAllNotificationsLoaded) return;

  page.value += 1;
  store.dispatch('notifications/index', {
    page: page.value,
    status: status.value,
    type: type.value,
    sortOrder: sortOrder.value,
  });
};

const markNotificationAsRead = async notificationItem => {
  useTrack(INBOX_EVENTS.MARK_NOTIFICATION_AS_READ);

  const { id, primaryActorId, primaryActorType } = notificationItem;
  try {
    await store.dispatch('notifications/read', {
      id,
      primaryActorId,
      primaryActorType,
      unreadCount: meta.value.unreadCount,
    });

    useAlert(t('INBOX.ALERTS.MARK_AS_READ'));
    store.dispatch('notifications/unReadCount');
  } catch {
    // error
  }
};

const markNotificationAsUnRead = async notificationItem => {
  useTrack(INBOX_EVENTS.MARK_NOTIFICATION_AS_UNREAD);
  redirectToInbox();

  const { id } = notificationItem;

  try {
    await store.dispatch('notifications/unread', { id });
    useAlert(t('INBOX.ALERTS.MARK_AS_UNREAD'));
    store.dispatch('notifications/unReadCount');
  } catch {
    // error
  }
};

const deleteNotification = async notificationItem => {
  useTrack(INBOX_EVENTS.DELETE_NOTIFICATION);
  redirectToInbox();

  try {
    await store.dispatch('notifications/delete', {
      notification: notificationItem,
      unread_count: meta.value.unreadCount,
      count: meta.value.count,
    });

    useAlert(t('INBOX.ALERTS.DELETE'));
  } catch {
    // error
  }
};

const openVoiceDialer = () => {
  window.dispatchEvent(new CustomEvent('voice:openDialer'));
};

const setSavedFilter = () => {
  const { inbox_filter_by: filterBy = {} } = uiSettings.value;
  const { status: savedStatus, type: savedType, sort_by: sortBy } = filterBy;
  status.value = savedStatus;
  type.value = savedType;
  sortOrder.value = sortBy || wootConstants.INBOX_SORT_BY.NEWEST;
  store.dispatch('notifications/setNotificationFilters', inboxFilters.value);
};

const openConversation = async notificationItem => {
  const {
    id,
    primaryActorId,
    primaryActorType,
    primaryActor: { inboxId, id: conversationId },
    notificationType,
  } = notificationItem;

  if (route.params.id === String(conversationId)) return;

  useTrack(INBOX_EVENTS.OPEN_CONVERSATION_VIA_INBOX, {
    notificationType,
  });

  try {
    await store.dispatch('notifications/read', {
      id,
      primaryActorId,
      primaryActorType,
      unreadCount: meta.value.unreadCount,
    });

    // to update the unread count in the store realtime
    store.dispatch('notifications/unReadCount');

    router.push({
      name: 'inbox_view_conversation',
      params: { inboxId, type: 'conversation', id: conversationId },
    });
  } catch {
    // error
  }
};

watch(
  inboxFilters,
  (newVal, oldVal) => {
    if (newVal !== oldVal) {
      store.dispatch('notifications/updateNotificationFilters', newVal);
    }
  },
  { deep: true }
);

watch(currentConversationId, () => {
  nextTick(scrollActiveIntoView);
});

onMounted(() => {
  scrollActiveIntoView();
  store.dispatch('inboxes/get');
  setSavedFilter();
  fetchNotifications();
});
</script>

<template>
  <section class="tic-inbox-layout flex w-full h-full bg-n-solid-1">
    <div
      class="flex flex-col h-full w-full lg:min-w-[340px] lg:max-w-[340px] ltr:border-r rtl:border-l border-n-weak"
      :class="!currentConversationId ? 'flex' : 'hidden xl:flex'"
    >
      <div class="tic-inbox-sidebar-header">
        <div class="tic-inbox-search-row">
          <label class="tic-inbox-search">
            <span class="i-lucide-search size-4" />
            <input
              v-model="searchQuery"
              type="search"
              :placeholder="INBOX_SIDEBAR_COPY.searchPlaceholder"
            />
          </label>
          <button
            type="button"
            class="tic-inbox-call-button"
            :title="INBOX_SIDEBAR_COPY.callTitle"
            @click="openVoiceDialer"
          >
            <span class="i-lucide-phone size-4" />
          </button>
        </div>

        <div class="tic-inbox-tabs">
          <button
            type="button"
            class="tic-inbox-tab"
            :class="{ 'is-active': activeAssigneeTab === 'mine' }"
            @click="activeAssigneeTab = 'mine'"
          >
            {{ INBOX_SIDEBAR_COPY.mine }}
          </button>
          <button
            type="button"
            class="tic-inbox-tab"
            :class="{ 'is-active': activeAssigneeTab === 'unassigned' }"
            @click="activeAssigneeTab = 'unassigned'"
          >
            {{ INBOX_SIDEBAR_COPY.unassigned }}
          </button>
          <button
            type="button"
            class="tic-inbox-tab"
            :class="{ 'is-active': activeAssigneeTab === 'all' }"
            @click="activeAssigneeTab = 'all'"
          >
            {{ INBOX_SIDEBAR_COPY.all }}
          </button>
        </div>

        <div class="tic-inbox-filter-row">
          <select v-model="selectedViewFilter" class="tic-inbox-select">
            <option value="all">{{ INBOX_SIDEBAR_COPY.all }}</option>
            <option value="unattended">
              {{ INBOX_SIDEBAR_COPY.unattended }}
            </option>
            <option value="mentions">{{ INBOX_SIDEBAR_COPY.mentions }}</option>
          </select>

          <select
            v-if="connectedInboxOptions.length"
            v-model="selectedChannelId"
            class="tic-inbox-select"
          >
            <option value="">{{ INBOX_SIDEBAR_COPY.channels }}</option>
            <option
              v-for="inboxItem in connectedInboxOptions"
              :key="inboxItem.id"
              :value="inboxItem.id"
            >
              {{ inboxItem.name }}
            </option>
          </select>
        </div>
      </div>
      <div
        ref="notificationList"
        class="flex flex-col gap-0.5 w-full h-full pb-4 overflow-x-hidden px-2 overflow-y-auto divide-y divide-n-weak [&>*:hover]:!border-y-transparent [&>*.active]:!border-y-transparent [&>*:hover+*]:!border-t-transparent [&>*.active+*]:!border-t-transparent"
      >
        <InboxCard
          v-for="notificationItem in filteredNotifications"
          :key="notificationItem.id"
          :inbox-item="notificationItem"
          :state-inbox="stateInbox(notificationItem.primaryActor?.inboxId)"
          class="inbox-card rounded-none hover:rounded-lg hover:bg-n-alpha-1 dark:hover:bg-n-alpha-3"
          :class="
            currentConversationId === notificationItem.primaryActor?.id
              ? 'bg-n-alpha-1 dark:bg-n-alpha-3 rounded-lg active'
              : ''
          "
          @mark-notification-as-read="markNotificationAsRead"
          @mark-notification-as-un-read="markNotificationAsUnRead"
          @delete-notification="deleteNotification"
          @context-menu-open="isInboxContextMenuOpen = true"
          @context-menu-close="isInboxContextMenuOpen = false"
          @click="openConversation(notificationItem)"
        />
        <div v-if="uiFlags.isFetching" class="flex justify-center my-4">
          <Spinner class="text-n-brand" />
        </div>
        <p
          v-if="showEmptyState"
          class="p-4 text-sm font-medium text-center text-n-slate-10"
        >
          {{ $t('INBOX.LIST.NO_NOTIFICATIONS') }}
        </p>
        <IntersectionObserver
          v-if="!showEndOfList && !uiFlags.isFetching"
          :options="infiniteLoaderOptions"
          @observed="loadMoreNotifications"
        />
      </div>
    </div>
    <router-view />
    <CmdBarConversationSnooze />
  </section>
</template>

<style scoped lang="scss">
.tic-inbox-sidebar-header {
  display: grid;
  flex-shrink: 0;
  gap: 1rem;
  padding: 1.25rem 1.25rem 1rem;
}

.tic-inbox-search-row,
.tic-inbox-filter-row {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  width: 100%;
}

.tic-inbox-search-row {
  height: 2.375rem;
}

.tic-inbox-filter-row {
  min-height: 2rem;
}

.tic-inbox-search {
  display: flex;
  align-items: center;
  flex: 1;
  min-width: 0;
  height: 2.375rem;
  padding: 0 0.875rem;
  border: 1px solid rgba(255, 255, 255, 0.12);
  border-radius: 1.25rem;
  background: rgba(255, 255, 255, 0.08);
  color: #9bd8ff;
  box-sizing: border-box;
  line-height: 1;

  input {
    display: block;
    width: 100%;
    height: 1rem !important;
    min-height: 0 !important;
    min-width: 0;
    margin: 0 0 0 0.5rem !important;
    padding: 0 !important;
    border: 0;
    outline: 0;
    background: transparent !important;
    box-shadow: none !important;
    appearance: none;
    color: rgba(255, 255, 255, 0.94);
    font-size: 0.8125rem;
    line-height: 1;

    &::placeholder {
      color: rgba(191, 219, 254, 0.8);
    }

    &::-webkit-search-decoration,
    &::-webkit-search-cancel-button {
      display: none;
    }
  }
}

.tic-inbox-call-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 2.375rem;
  height: 2.375rem;
  flex-shrink: 0;
  border: 1px solid rgba(38, 217, 247, 0.3);
  border-radius: 0.75rem;
  background: rgba(38, 217, 247, 0.12);
  color: #26d9f7;
  line-height: 1;
}

.tic-inbox-tabs {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  align-items: center;
  gap: 0.25rem;
  height: 2.375rem;
  padding: 0.25rem;
  border: 1px solid rgba(255, 255, 255, 0.1);
  border-radius: 999px;
  background: rgba(0, 0, 0, 0.18);
}

.tic-inbox-tab {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 0;
  height: 1.875rem;
  border: 0;
  border-radius: 999px;
  background: transparent;
  color: rgba(191, 219, 254, 0.88);
  font-size: 0.8125rem;
  font-weight: 700;
  line-height: 1;
  white-space: nowrap;

  &.is-active {
    background: rgba(255, 255, 255, 0.12);
    color: #ffffff;
    box-shadow: 0 0.65rem 1.5rem rgba(0, 0, 0, 0.16);
  }
}

.tic-inbox-select {
  flex: 1;
  width: 100%;
  min-width: 0;
  height: 2rem;
  min-height: 0 !important;
  margin: 0 !important;
  padding: 0 0.75rem !important;
  border: 1px solid rgba(255, 255, 255, 0.12);
  border-radius: 1rem;
  outline: 0;
  background: rgba(255, 255, 255, 0.08);
  color: rgba(255, 255, 255, 0.94);
  font-size: 0.75rem;
  line-height: 1;

  option {
    background: #06040e;
    color: #ffffff;
  }
}

:global(body:not(.dark)) {
  .tic-inbox-search {
    border-color: rgba(15, 23, 42, 0.08);
    background: #ffffff;
    color: #0f6fa2;
    box-shadow: none;

    input {
      color: #0f172a;

      &::placeholder {
        color: #53657f;
      }
    }
  }

  .tic-inbox-tabs {
    border-color: rgba(15, 23, 42, 0.08);
    background: #ffffff;
    box-shadow: none;
  }

  .tic-inbox-tab {
    color: #334155;

    &.is-active {
      background: rgba(139, 42, 201, 0.12);
      color: #111827;
      box-shadow: none;
    }
  }

  .tic-inbox-select {
    border-color: rgba(15, 23, 42, 0.08);
    background: #ffffff;
    color: #111827;
    box-shadow: none;

    option {
      background: #ffffff;
      color: #111827;
    }
  }

  .tic-inbox-call-button {
    border-color: rgba(14, 165, 233, 0.28);
    background: rgba(38, 217, 247, 0.15);
    color: #0284c7;
  }
}
</style>
