<script setup lang="ts">
const props = withDefaults(defineProps<{
  step?: number
  full?: boolean
}>(), {
  step: 0,
  full: false,
})

const on = (n: number) => props.full || props.step >= n
</script>

<template>
  <svg class="dmap" viewBox="0 0 920 360" xmlns="http://www.w3.org/2000/svg">
    <defs>
      <marker v-for="c in ['amber', 'green', 'grey', 'blue']" :id="`dm-${c}`" :key="c"
              viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7"
              orient="auto-start-reverse">
        <path d="M0,0 L10,5 L0,10 z" :class="`fill-${c}`" />
      </marker>
    </defs>

    <rect class="kernel" x="320" y="10" width="280" height="255" />
    <text class="klabel" x="332" y="30">kernel</text>

    <g :class="['gate', { filled: full }]">
      <rect x="370" y="95" width="180" height="92" />
      <template v-if="!full">
        <text class="qmark" x="460" y="143">?</text>
        <text class="qsub" x="460" y="170">quem decide?</text>
      </template>
      <template v-else>
        <text class="gtitle" x="460" y="115">AMFI · csflags</text>
        <text class="ghex" x="382" y="138">0x4</text>
        <text class="gline" x="446" y="138">GET_TASK_ALLOW</text>
        <text class="ghex" x="382" y="156">0x10000</text>
        <text class="gline" x="446" y="156">RUNTIME</text>
        <text class="ghex" x="382" y="174">0x10</text>
        <text class="gline" x="446" y="174">FORCED_LV</text>
      </template>
    </g>

    <g v-if="full" class="sip">
      <rect x="410" y="40" width="100" height="26" />
      <text x="460" y="58">SIP</text>
      <line class="e grey dash" x1="460" y1="66" x2="460" y2="93" marker-end="url(#dm-grey)" />
      <text class="elabel" x="470" y="84">muda a política</text>
    </g>

    <rect class="target" x="720" y="112" width="190" height="58" />
    <text class="tlabel" x="815" y="146">target</text>

    <g :class="['path', { on: on(1) }]">
      <rect class="tool amber" x="10" y="30" width="160" height="46" />
      <text class="tname amber" x="90" y="58">lldb</text>
      <line class="e amber" x1="170" y1="53" x2="368" y2="115" marker-end="url(#dm-amber)" />
      <text class="elabel amber" x="176" y="44">ptrace + task port</text>
    </g>

    <g :class="['path', { on: on(2) }]">
      <rect class="tool grey" x="10" y="110" width="160" height="46" />
      <text class="tname grey" x="90" y="138">vmmap</text>
      <line class="e grey" x1="170" y1="133" x2="368" y2="138" marker-end="url(#dm-grey)" />
      <text class="elabel grey" x="176" y="125">task port · .read</text>
    </g>

    <g :class="['path', { on: on(3) }]">
      <rect class="tool green" x="10" y="190" width="160" height="46" />
      <text class="tname green" x="90" y="218">hddb</text>
      <line class="e green" x1="170" y1="213" x2="368" y2="165" marker-end="url(#dm-green)" />
      <text class="elabel green" x="176" y="246">task port + exc port</text>
    </g>

    <g :class="['path', { on: on(1) || on(2) || on(3) }]">
      <line class="e blue" x1="550" y1="141" x2="718" y2="141" marker-end="url(#dm-blue)" />
      <text class="elabel blue" x="612" y="132">task port</text>
    </g>

    <g :class="['path', { on: on(4) }]">
      <rect class="tool grey dashed" x="10" y="292" width="160" height="46" />
      <text class="tname grey" x="90" y="320">DYLD_INTERPOSE</text>
      <polyline class="e grey dash" points="170,315 815,315 815,172" marker-end="url(#dm-grey)" />
      <text class="elabel grey" x="480" y="306">dyld · antes da main() · sem kernel</text>
      <line v-if="full" class="e grey dash" x1="460" y1="313" x2="460" y2="189" marker-end="url(#dm-grey)" />
      <text v-if="full" class="elabel grey" x="470" y="235">dyld lê o csflags</text>
    </g>
  </svg>
</template>

<style scoped>
.dmap {
  width: 100%;
  height: auto;
  font-family: 'Monaco', 'Menlo', monospace;
}

.kernel {
  fill: rgba(59, 130, 246, 0.06);
  stroke: #3b82f6;
  stroke-width: 1;
}
.klabel {
  fill: #b9d2ff;
  font-size: 13px;
  opacity: 0.8;
}

.gate rect {
  fill: rgba(0, 0, 0, 0.6);
  stroke: #3b82f6;
  stroke-dasharray: 4 3;
}
.gate.filled rect {
  stroke-dasharray: none;
  fill: rgba(59, 130, 246, 0.14);
}
.qmark {
  fill: #b9d2ff;
  font-size: 40px;
  text-anchor: middle;
}
.qsub,
.gtitle {
  fill: #b9d2ff;
  font-size: 12px;
  text-anchor: middle;
}
.gline {
  fill: #e6edff;
  font-size: 12px;
}
.ghex {
  fill: #b9d2ff;
  font-size: 12px;
  opacity: 0.75;
}

.sip rect {
  fill: none;
  stroke: #6b7280;
  stroke-dasharray: 4 3;
}
.sip text {
  fill: #c9ccd1;
  font-size: 12px;
  text-anchor: middle;
}
.sip .elabel {
  text-anchor: start;
}

.target {
  fill: rgba(107, 114, 128, 0.12);
  stroke: #6b7280;
}
.tlabel {
  fill: #c9ccd1;
  font-size: 15px;
  text-anchor: middle;
}

.tool {
  fill: rgba(0, 0, 0, 0.6);
  stroke-width: 1;
}
.tool.dashed {
  stroke-dasharray: 5 3;
}
.tname {
  font-size: 14px;
  text-anchor: middle;
}
.elabel {
  font-size: 11px;
  opacity: 0.85;
}

.e {
  stroke-width: 1.4;
  fill: none;
}
.e.dash {
  stroke-dasharray: 5 4;
}

.amber { stroke: #e7c44d; fill: #e7c44d; }
.green { stroke: #00ff41; fill: #00ff41; }
.grey  { stroke: #9aa0a6; fill: #c9ccd1; }
.blue  { stroke: #3b82f6; fill: #b9d2ff; }
rect.tool { fill: rgba(0, 0, 0, 0.6); }
.e.amber, .e.green, .e.grey, .e.blue { fill: none; }
text.amber, text.green, text.grey, text.blue { stroke: none; }

.fill-amber { fill: #e7c44d; }
.fill-green { fill: #00ff41; }
.fill-grey  { fill: #9aa0a6; }
.fill-blue  { fill: #3b82f6; }

.path {
  opacity: 0;
  transition: opacity 0.45s ease;
}
.path.on {
  opacity: 1;
}
</style>
