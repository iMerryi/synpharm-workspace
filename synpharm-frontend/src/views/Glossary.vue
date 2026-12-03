<template>
  <div class="gl">
    <Sidebar />
    <main class="gl__main">
      <div class="page">
        <PageHeader
          icon="📖"
          title="术语词典"
          subtitle="平台里的专业词，都翻译成大白话；边看边查，不用记"
        />

        <NoviceTip />

        <div class="gl__toolbar">
          <input
            v-model.trim="keyword"
            type="search"
            class="gl__search"
            placeholder="搜一个词，例如：基线、候选、QED"
            aria-label="搜索术语"
          />
          <span class="gl__count">{{ filtered.length }} / {{ GLOSSARY.length }} 条</span>
        </div>

        <div v-if="filtered.length" class="gl__grid">
          <article v-for="item in filtered" :key="item.key" class="gl__card">
            <h3 class="gl__term">{{ item.term }}</h3>
            <p class="gl__plain">{{ item.plain }}</p>
            <p v-if="item.why" class="gl__why">{{ item.why }}</p>
          </article>
        </div>

        <EmptyState
          v-else
          icon="🔍"
          title="没有找到这个词"
          :description="`换个说法试试，或者直接在搜索框里输入「${keyword}」的一部分。`"
        />
      </div>
    </main>
  </div>
</template>

<script setup lang="ts">
/**
 * 术语词典页。
 *
 * 数据全部来自 `data/novice.ts` 的 `GLOSSARY`：加新词只改配置，不改本页面。
 * 这一页不看新手开关 —— 即使关掉新手模式，用户仍可以主动进来查词；
 * 区别只在「页面上的 ? 是否自动点亮」。
 */
import { computed, ref } from 'vue'
import Sidebar from '@/components/Sidebar.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import NoviceTip from '@/components/novice/NoviceTip.vue'
import EmptyState from '@/components/ui/EmptyState.vue'
import { GLOSSARY } from '@/data/novice'

const keyword = ref('')

const filtered = computed(() => {
  const q = keyword.value.toLowerCase()
  if (!q) return GLOSSARY
  return GLOSSARY.filter((t) =>
    `${t.term} ${t.plain} ${t.why ?? ''}`.toLowerCase().includes(q)
  )
})
</script>

<style lang="scss" scoped>
.gl {
  display: flex;
  min-height: 100vh;
  background: $bg-secondary;
}

.gl__main {
  flex: 1;
  padding: $spacing-lg $spacing-xl $spacing-2xl;
}

.page {
  display: flex;
  flex-direction: column;
  gap: $spacing-md;
}

.gl__toolbar {
  display: flex;
  gap: $spacing-sm;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
}

.gl__search {
  flex: 1;
  min-width: 220px;
  max-width: 420px;
  padding: 8px 10px;
  border: 1px solid $color-border;
  border-radius: $radius-control;
  background: $color-surface;
  font-size: $font-size-sm;
  color: $color-text;

  &:focus {
    outline: none;
    border-color: $accent-color;
    box-shadow: 0 0 0 3px rgba($accent-color, 0.12);
  }
}

.gl__count {
  font-size: $font-size-xs;
  color: $color-text-faint;
}

.gl__grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
  gap: $spacing-sm;
}

.gl__card {
  padding: $spacing-md;
  border: 1px solid $color-border;
  border-radius: $radius-card;
  background: $color-surface;
  box-shadow: $shadow-card;
}

.gl__term {
  margin: 0 0 6px;
  font-size: $font-size-base;
  font-weight: $font-weight-semibold;
  color: $color-text;
}

.gl__plain {
  margin: 0;
  font-size: $font-size-sm;
  line-height: 1.65;
  color: $color-text-soft;
}

.gl__why {
  margin: 8px 0 0;
  padding-top: 8px;
  border-top: 1px dashed $color-border-soft;
  font-size: $font-size-xs;
  line-height: 1.65;
  color: $color-text-faint;
}
</style>
