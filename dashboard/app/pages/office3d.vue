<script setup lang="ts">
// Office 3D: every project is a room, every agent a character at a desk
// (utils/office3d.ts). Who is working, who waits for a person and who is free
// come from the jobs list; it refreshes itself as jobs change.
import type { Office3D, OfficeAgent, OfficeRoom } from '~/utils/office3d'

interface Job { id: string, project_id: string, agent_id: string, status: string, title: string, conversation_id: string }
interface ChatAgents { agents: Agent[] }

const { t } = useLang()
const host = ref<HTMLElement>()
const picked = ref<string | null>(null)
const roomFilter = ref('all')
let office: Office3D | null = null

const { data: projData, error: projError, refresh: refreshProjects } = useLiveFetch<{ projects: Project[] }>('/api/projects', { lazy: true })
const { data: running, refresh: refreshRunning } = useLiveFetch<{ jobs: Job[] }>('/api/jobs?status=running&limit=200', { lazy: true })
const { data: waiting, refresh: refreshWaiting } = useLiveFetch<{ jobs: Job[] }>('/api/jobs?status=needs_input&limit=200', { lazy: true })

// each project's agents (paused ones too: they sit greyed at their desk)
const agentsBy = ref<Record<string, Agent[]>>({})
watch(projData, async (d) => {
  const list = d?.projects ?? []
  const pairs = await Promise.all(list.map(async (p) => {
    try {
      const r = await $fetch<ChatAgents>(`/api/projects/${p.id}/chat/agents`)
      return [p.id, r.agents] as const
    } catch {
      return [p.id, [] as Agent[]] as const
    }
  }))
  agentsBy.value = Object.fromEntries(pairs)
}, { immediate: true })

// a safety net beside the live refresh: jobs end without a table notice sometimes
const timer = setInterval(() => { refreshRunning(); refreshWaiting() }, 8000)
onBeforeUnmount(() => clearInterval(timer))

const rooms = computed<OfficeRoom[]>(() => {
  const busy = new Map<string, Job>()
  for (const j of running.value?.jobs ?? []) if (j.agent_id) busy.set(j.agent_id, j)
  const wait = new Map<string, Job>()
  for (const j of waiting.value?.jobs ?? []) if (j.agent_id) wait.set(j.agent_id, j)
  return (projData.value?.projects ?? [])
    .filter(p => roomFilter.value === 'all' || p.id === roomFilter.value)
    .map(p => ({
      id: p.id,
      name: p.name,
      agents: (agentsBy.value[p.id] ?? []).map((a): OfficeAgent => {
        const w = wait.get(a.id)
        const r = busy.get(a.id)
        const state = a.enabled === false ? 'paused' : w ? 'waiting' : r ? 'working' : 'idle'
        return { id: a.id, name: a.name, role: a.role, color: a.avatar?.color ?? '', state, task: (w ?? r)?.title ?? '' }
      })
    }))
})

const counts = computed(() => {
  const c = { working: 0, waiting: 0, idle: 0, paused: 0 }
  for (const r of rooms.value) for (const a of r.agents) c[a.state]++
  return c
})

const pickedInfo = computed(() => {
  for (const r of rooms.value) {
    const a = r.agents.find(x => x.id === picked.value)
    if (a) return { ...a, projectId: r.id, projectName: r.name }
  }
  return null
})

const roomItems = computed(() => [
  { label: t('o3d.allRooms'), value: 'all' },
  ...(projData.value?.projects ?? []).map(p => ({ label: p.name, value: p.id }))
])

onMounted(async () => {
  const { Office3D } = await import('~/utils/office3d')
  if (!host.value) return
  office = new Office3D(host.value, (id) => { picked.value = id })
  office.update(rooms.value)
})
watch(rooms, r => office?.update(r), { deep: true })
watch(picked, id => office?.focus(id))
onBeforeUnmount(() => office?.dispose())

const ready = computed(() => !!projData.value && !!running.value && !!waiting.value)
const empty = computed(() => ready.value && rooms.value.every(r => r.agents.length === 0))
</script>

<template>
  <PageShell :title="t('o3d.title')" body="p-0 min-h-0 overflow-hidden flex flex-col">
    <div class="flex flex-wrap items-center gap-2 border-b border-(--ui-border) px-3 py-2 text-sm">
      <USelect v-model="roomFilter" :items="roomItems" :loading="!projData" size="sm" class="w-48" />
      <template v-if="ready">
        <UBadge color="success" variant="subtle" :label="t('o3d.count.working', { n: counts.working })" />
        <UBadge color="warning" variant="subtle" :label="t('o3d.count.waiting', { n: counts.waiting })" />
        <UBadge color="neutral" variant="subtle" :label="t('o3d.count.idle', { n: counts.idle })" />
        <UBadge v-if="counts.paused" color="neutral" variant="outline" :label="t('o3d.count.paused', { n: counts.paused })" />
      </template>
      <USkeleton v-else class="h-5 w-56" />
      <span class="ms-auto text-xs text-(--ui-text-muted) max-sm:hidden">{{ t('o3d.hint') }}</span>
    </div>
    <UAlert v-if="projError" color="error" variant="subtle" :title="apiError(projError)" class="m-3" :actions="[{ label: t('common.refresh'), onClick: () => refreshProjects() }]" />
    <div class="relative min-h-0 flex-1">
      <div ref="host" class="o3d absolute inset-0" />
      <div v-if="!ready" class="absolute inset-0 grid place-items-center">
        <USkeleton class="h-2/3 w-2/3" />
      </div>
      <div v-else-if="empty" class="absolute inset-x-0 top-6 mx-auto w-fit rounded-md bg-(--ui-bg-elevated) px-4 py-3 text-sm shadow">
        {{ t('o3d.empty') }}
        <UButton to="/projects" size="xs" variant="link" :label="t('o3d.toProjects')" />
      </div>
      <div v-if="pickedInfo" class="absolute end-3 top-3 w-72 space-y-2 rounded-lg border border-(--ui-border) bg-(--ui-bg) p-3 text-sm shadow-lg">
        <div class="flex items-start justify-between gap-2">
          <div class="min-w-0">
            <div class="truncate font-semibold">{{ pickedInfo.name }}</div>
            <div class="truncate text-xs text-(--ui-text-muted)">{{ pickedInfo.role }} · {{ pickedInfo.projectName }}</div>
          </div>
          <UButton icon="i-lucide-x" size="xs" color="neutral" variant="ghost" :aria-label="t('o3d.close')" @click="picked = null" />
        </div>
        <UBadge :color="pickedInfo.state === 'working' ? 'success' : pickedInfo.state === 'waiting' ? 'warning' : 'neutral'" variant="subtle" :label="t(`o3d.state.${pickedInfo.state}`)" />
        <p v-if="pickedInfo.task" class="line-clamp-3 text-xs">{{ pickedInfo.task }}</p>
        <UButton :to="`/projects/${pickedInfo.projectId}?tab=chat`" size="sm" icon="i-lucide-messages-square" :label="t('o3d.openChat')" block />
      </div>
    </div>
  </PageShell>
</template>

<style>
.o3d .o3d-room { font: 600 13px/1.2 system-ui, sans-serif; color: #0f172a; background: #f8fafcdd; padding: 3px 8px; border-radius: 6px; white-space: nowrap; }
.o3d .o3d-name { font: 500 11px/1.2 system-ui, sans-serif; color: #fff; background: #0f172acc; padding: 1px 6px; border-radius: 999px; white-space: nowrap; }
.o3d .o3d-name.is-picked { background: #2563eb; }
.o3d .o3d-bubble { font: 11px/1.3 system-ui, sans-serif; max-width: 180px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: #052e16; background: #dcfce7; border: 1px solid #22c55e; padding: 2px 6px; border-radius: 8px; }
.o3d .o3d-bubble[data-state='waiting'] { color: #451a03; background: #fef3c7; border-color: #f59e0b; }
</style>
