<!-- page 1 of 17 -->

Tencent Yuanbao

PROGRAMMATIC SEARCH AGENTS: EXTENDING AGENTIC SEARCH BEYOND QUERY REFORMULATION

Jiaming Qian<sup>1,2,∗</sup> Huiyan Yang<sup>2</sup> Mandi Liu<sup>2</sup>

Jie Liu<sup>2</sup> Wenkai Shen<sup>1</sup>

Jin Ma<sup>2</sup> Dezhi Ye<sup>2</sup> Chaochao Chen<sup>1</sup>

Pengyang Zhou<sup>1</sup> Jing Jin<sup>3</sup>

1 Zhejiang University 2 Yuanbao Team, Tencent 3 Peking University

## ABSTRACT

Search agents adapt their queries, yet fixed search interfaces leave candidate processing and evidence presentation outside the agent’s direct control. Our trajectory analysis shows that supporting passages can be retrieved yet never delivered to the agent; a same-page oracle intervention shows that changing the returned evidence can reduce subsequent search. We introduce Programmatic Search Agent (PSA), which makes a local executable computation over candidates the unit of a search action. PSA unifies a persistent candidate workspace, flexible primitive composition, and selective evidence presentation. It incrementally generates program cells that reuse candidates, execute dependent operations, and select what the agent inspects next. The runtime resolves specified data dependencies within each cell, while the agent adapts its search strategy across cells as new evidence arrives. We compare PSA with the Query-based Agent and Tool-based Agent on InfoSeek-Eval and BrowseComp-Plus using five policy backbones without taskspecific training. All three interfaces share the search substrate, and the Toolbased Agent also shares PSA’s primitives and persistent workspace. Relative to the Query-based Agent, PSA improves macro-averaged task success by 4.00 and 7.56 percentage points on the two benchmarks, respectively; within-backbone reductions in final-step tokens average 28.3% and 33.9%. These results support extending agent control beyond query reformulation to the processing and presentation of retrieved evidence. Code will be released subject to approval.

## 1 INTRODUCTION

Effective search requires more than finding relevant pages: an agent must also identify and use the evidence they contain. Large language model agents interleave reasoning and retrieval, reformulating queries to follow leads, resolve relations, and verify candidate answers (Jin et al., 2025b; Li et al., 2026). Yet a fixed search(query) interface leaves candidate processing outside the agent’s direct control: the pipeline decides which candidates to retain, how to rank them, and which passages to return. The agent can revise its query, but cannot directly revisit those processing choices. This raises our central question: Should agents only reformulate queries, or also control how retrieved candidates are processed and presented?

ar[Xi](https://arxiv.org/abs/2610.06689v1)v:[2610](https://arxiv.org/abs/2610.06689v1).[06689](https://arxiv.org/abs/2610.06689v1)v[1](https://arxiv.org/abs/2610.06689v1) [cs.[CL](https://arxiv.org/abs/2610.06689v1)] [5 O](https://arxiv.org/abs/2610.06689v1)ct [2026](https://arxiv.org/abs/2610.06689v1)

Our motivating analysis shows why this distinction matters. In natural Query-based Agent trajectories on BrowseComp-Plus (Chen et al., 2026), supporting passages can reach the extraction stage without ever appearing in the agent’s observations; later search recovers only some of these omissions (Section 2). A controlled oracle intervention reveals the downstream consequences: for complete omissions, substituting a supporting passage from the same retrieved page improves task success and reduces subsequent search decisions in the analyzed cohort. The bottleneck can therefore lie not only in finding evidence, but also in processing and presenting evidence already retrieved. These findings motivate giving the agent control over this part of the search process. Exposing individual search operations as tools provides finer control, but leaves open the appropriate unit of interaction. In our stepwise Tool-based Agent, independent calls can be batched, whereas dependent stages require separate model turns to consume preceding outputs. However, a

<small><span class="docvortex-page-footnote" data-block-type="page_footnote" style="color:#6b7280"><sup>\*</sup>Work done during internship at Tencent Yuanbao.</span></small>

1

<!-- page 2 of 17 -->

Tencent Yuanbao

![Image block](doc:1cc13f1/tier:flash/page:2/block:2)

<details>
<summary>image content</summary>

Query-based Agent        Tool-based Agent        PSA (Ours)
Agent        Agent        Agent
Program cell
pool = filter(prev, keep)
Tool call
search(q )₁
if len(pool) < k:
new = retrieve(q)
Next
search(q ), …₂
rerank(pool, top_k=m)
Next
Next
pool = dedupe(pool + new)
tool
top = rerank(pool)
query
cell
result = extract(top, need)
call
Fixed pipeline        Selected tool
Cell execution
yes
filter        retrieve dedupe
size < k
retrieve        filter
retrieve        filter
no
rerank        extract
rerank        extract
prev (q)
rerank     extract
Observation        Observation        Observation
</details>

Figure 1: From query generation to programmatic search. All three agents iteratively act on search observations, but differ in their decision units: queries, tool calls, or a program cell. The Querybased Agent invokes a fixed search pipeline, the Tool-based Agent selects one primitive stage per turn (possibly batching independent calls), and PSA generates executable cells that compose operations over retained and new candidates. The illustrated cell filters retained candidates, conditionally retrieves and merges more candidates, then reranks and extracts evidence within one action.

data dependency need not require a new model judgment: once the agent has specified how to retrieve, rerank, and extract, the runtime can execute that sequence before returning control for further reasoning. Building on composable retrieval pipelines (Macdonald & Tonellotto, 2020), executable agent actions (Wang et al., 2024), and tool planning (Kim et al., 2024), we make a local computation over candidates the unit of a search action (Figure 1).

Inspired by Perplexity’s Search as Code architecture (Perplexity, 2026), we introduce **Programmatic Search Agent (PSA)**. Conditioned on the task, interaction history, and a compact description of retained state, PSA incrementally generates executable program cells. Three mechanisms organize this control: a persistent candidate workspace retains objects for later reuse; flexible primitive composition combines retrieval, filtering, reranking, extraction, and deduplication through variables, collection operations, and bounded control flow; and selective evidence presentation determines which results become the next observation. For example, a cell can filter and re-extract from a retained pool without another query, then return selected source notes while keeping the underlying candidates available. Each new observation guides the next cell, so the search strategy evolves with the evidence. A cell may contain a single operation when immediate feedback is needed, or a dependent chain when its processing logic can already be specified. We evaluate PSA against the Query-based Agent and Tool-based Agent on InfoSeek-Eval and BrowseComp-Plus with five policy backbones and no task-specific parameter training. All three interfaces share the same search substrate; the Tool-based Agent also shares PSA’s primitives and persistent candidate workspace. PSA achieves the highest task success for all five backbones on InfoSeek-Eval and four of five on BrowseComp-Plus, while using the fewest final-step tokens in every backbone–dataset comparison. Relative to the Query-based Agent, macro-averaged task success improves by 4.00 and 7.56 percentage points on the two benchmarks, respectively; within-backbone reductions in final-step tokens average 28.3% and 33.9%. PSA also improves macro-averaged success over the Tool-based Agent, which shares its primitives and persistent workspace. Our contributions are threefold: (i) an empirical analysis of evidence-delivery limitations in fixed search pipelines, using natural trajectories and a same-page oracle intervention; (ii) PSA, a search interface that unifies persistent candidate reuse, flexible primitive composition, and selective evidence presentation within executable cells; and (iii) a cross-model evaluation of task success and final-step tokens, complemented by controlled feedback and decision-budget experiments.

## 2 THE LIMITS OF FIXED SEARCH PIPELINES

A search agent reasons over returned observations, not every candidate processed by the search pipeline. We examine the resulting evidence-delivery gap in two steps: trace whether supporting

2

<!-- page 3 of 17 -->

Tencent Yuanbao

![Image block](doc:1cc13f1/tier:flash/page:3/block:2)

<details>
<summary>image content</summary>

(a) Passage-delivery recall
(b) Supporting-passage outcomes
(c) Oracle task success
(d) Subsequent search effort
Cumulative share of tasks (%)
60
100
Supporting passages (%)
Control    Oracle delivery
Mean 65.1%
42.7%
41.4%
100
50
80
Task success (%)
Task density
80
40
60
60
30
15.9%
40
40
20
Control
20
20
10
Oracle delivery
74.5 83.6     63.3 80.0     88.0 88.0
0
0
0
0% 20% 40% 60% 80% 100%
Immediate    Later       Never
All omissions Complete     Partial
0 10 20 30 40 50
Final passage-delivery recall
Passage delivery outcome
Omission group
Search decisions after intervention
</details>

Figure 2: Evidence-delivery limitations of a fixed search pipeline. (a) Final passage-delivery recall across tasks with verified supporting passages (smoothed density and individual-task marks). (b) Outcomes for supporting passages: immediate delivery, later selection, or no delivery. (c) Judgebased task success under paired control and same-page oracle continuations. Error bars in (b–c) are source-stratified task-bootstrap 95% confidence intervals; (c) shows per-arm uncertainty. (d) Empirical cumulative distributions of subsequent search decisions for complete omissions: further left indicates fewer searches, not higher answer accuracy. Colors follow (c). Complete/partial refers to the target extraction event, not the entire interaction history.

passages available to extraction reach the agent, then test how changing the returned evidence affects subsequent search and answers while holding retrieved pages fixed at the intervention point.

## 2.1 TRACING EVIDENCE DELIVERY

**We trace supporting passages from extraction candidates to agent observations.** We analyze BrowseComp-Plus (Chen et al., 2026) trajectories from the Query-based Agent using DeepSeek-V4.1-Flash and a fixed retrieve–filter–rerank–extract pipeline. For benchmark-annotated supporting webpages, an LLM labeling and verification procedure identifies passages that support the reference answer or a factual constraint in the question. A passage is available once it enters the extraction candidate set and delivered when selected for a returned search response. Cohort construction, annotation, and accounting details appear in Appendix B.

**A substantial fraction of available support never reaches the agent.** Final passage-delivery recall ranges from no verified support delivered to complete delivery across tasks (Figure 2a). At the passage level, 42.7% of verified supporting passages are never delivered, although they entered the extraction candidate set; later search recovers only a minority of the initial omissions (Figure 2b). The gap therefore extends beyond page retrieval: useful passages can be present among the candidates yet excluded from the returned evidence.

## 2.2 INTERVENING ON EVIDENCE PRESENTATION

## A same-page oracle intervention tests whether omitted evidence matters downstream. We

replay saved tool calls to the first extraction event with verified support and construct paired continuations when that event omits supporting passages. From the same replayed prefix, the control receives the original response; the oracle replaces a selected passage with omitted verified support from the same retrieved webpage. Both arms use the same backbone and preserve the query, retrieved pages, pipeline, and returned item count at the intervention point. We distinguish complete omissions, where the target response returns no verified support, from partial omissions, where it returns some but omits other supporting passages.

**Repairing complete omissions improves task success and reduces subsequent search in this cohort.** Oracle delivery raises judge-based task success by 16.7 percentage points and reduces mean subsequent search decisions by 64.0% for complete omissions (Figure 2c–d). The cumulative curves show more oracle continuations ending after only a few additional searches. Partial omissions show no net success gain, suggesting that changing presentation is most useful when the target response otherwise exposes no verified support. Source-specific results and uncertainty estimates appear in Appendix B.

**These findings motivate agent-controlled candidate processing.** Query reformulation offers only indirect control over how retrieved evidence is processed and presented. PSA makes these choices explicit through a persistent candidate workspace, flexible primitive composition, and selective evidence presentation. We evaluate the practical value of this control through task success and final-step tokens under a shared search substrate.

3

<!-- page 4 of 17 -->

Tencent Yuanbao

![Image block](doc:1cc13f1/tier:flash/page:4/block:2)

<details>
<summary>image content</summary>

Continue
Agent: program-cell generation
Task + search state        PSA agent        Inspect observation
Task
Interpret current state
Context        Finish
Update evidence
Final
Plan search operations
Observed evidence
Decide next step
answer
Generate next cell
</>
History + state summary
Program cell        Observation
Runtime: program execution
Cell execution example
Flexible primitive composition
Selective evidence
New candidates
new = retrieve(q, top_k=k)
presentation
...        dedupe
Execute
pool = dedupe(previous + new)
+ filter    rerank    extract
Available
Returned
retrieve
focus = filter(pool, predicate)
evidence
evidence
reuse        retain
ranked = rerank(focus, top_k=m)
read
evidence = extract(ranked, need)
Persistent candidate workspace
result = [r["note"]
Fixed corpus
Choose evidence
...      previous (q)
for r in evidence[:3]]
</details>

Figure 3: Overview of Programmatic Search Agent (PSA). The policy generates a program cell from the question, interaction history, and workspace description. A persistent workspace retains candidates; executable cells compose operations over them; and the selected output determines the next observation. The policy then chooses another cell or a final answer. Retained objects and returned observations are distinct.

## 3 METHOD

Building on executable code actions (Wang et al., 2024), PSA makes local computation over candidates the unit of search. The policy generates an executable program cell that specifies search operations, their data dependencies, and the output to inspect. The runtime executes the cell over a persistent workspace, then returns control to the policy to interpret the result and choose the next action (Figure 3). The interface separates three choices: what candidate state to retain, how to process it, and what evidence to expose for the next decision. This also separates data dependencies, which the runtime can resolve within a cell, from decisions that require new model judgment. PSA uses a fixed policy backbone without task-specific parameter updates.

## 3.1 PERSISTENT CANDIDATE WORKSPACE

Candidate collections persist as addressable objects, not only as text in the interaction history. The policy can revisit, combine, or reprocess them in later cells without retrieving them again. It selects each action from the history and a compact description of this retained state. Given a question x and a fixed corpus D, its state before interaction t is

![Formula block](doc:1cc13f1/tier:flash/page:4/block:8)

where H<sub>t</sub> contains previously executed cells and their observations, and W<sub>t</sub> stores retained candidate collections and other cell variables. The projection σ describes available variable names, object types, and collection sizes, making stored objects addressable without exposing all of their contents. Conditioned on this state, the policy selects either a new cell or a terminal answer:

![Formula block](doc:1cc13f1/tier:flash/page:4/block:10)

where C is the supported restricted-Python cell language and Y the answer space. A Finish action terminates the interaction; an Execute action updates the workspace and returns an observation. Cells are generated incrementally, so each new observation can change the next search target, candidate collection, or sequence of operations. For example, a cell can store a merged evidence pool, and the next cell can select sources from that pool for a different extraction instruction. The source objects remain available even when their full contents were not shown in the preceding observation.

## 3.2 FLEXIBLE PRIMITIVE COMPOSITION

Five shared primitives define the operations available within each cell. Let C be an ordered collection whose elements retain source identifiers, content references, and retrieval-query provenance.

4

<!-- page 5 of 17 -->

Tencent Yuanbao

Collection order determines which candidates are selected by slicing or a per-call limit. The interfaces are

![Formula block](doc:1cc13f1/tier:flash/page:5/block:3)

(3)

(4)

![Formula block](doc:1cc13f1/tier:flash/page:5/block:6)

![Formula block](doc:1cc13f1/tier:flash/page:5/block:7)

retrieve obtains up to k candidates for query q; filter retains those satisfying predicate ϕ in their original order; and rerank selects up to k candidates using the retrieval query stored in their provenance. Reranking operates on a query-specific collection, keeping its ranking objective explicit. extract selects up to k evidence items according to instruction u and preserves their source identifiers. In Equation (7), ∥ concatenates collections, and dedupe keeps the first candidate for each document or passage key z, preserving survivor order. The policy supplies q, u, selection predicates, and requested sizes; the underlying search components remain fixed (Section 4). Following the compositional view of retrieval (Macdonald & Tonellotto, 2020), cells specify operation graphs rather than invoke a mandatory pipeline. A cell may acquire new candidates, reprocess retained candidates, or combine both, expressing dependencies and local transformations within one action. Variable assignment connects primitive outputs to later inputs, while list operations, bounded loops, and conditionals specify how collections are processed. Variables can reference results from the current cell or previous cells. Local collection operations and deduplication require no additional retrieval or model calls. The following abbreviated excerpt from an executed cell (Appendix D) reprocesses a collection retained from the preceding cell, with no new retrieval:

evidence\_pool = merged # Reuse the previous cell’s candidates. focus = **filter**(evidence\_pool, predicate) ranked = rerank(focus) grounded = extract(ranked, instruction) result = {"ids": [r["passage\_id"] **for** r **in** grounded], "notes": [r["note"][:1600] **for** r **in** grounded[:3]]} result # Return this view to the agent; retain workspace objects.

Here, merged was created in the previous cell; predicate and instruction abbreviate the original title condition and relation to verify, given in Appendix D. The retained pool is filtered before reranking and extraction, rather than reacquired through another query. Other cells can instead retrieve and merge new evidence. Collection operations preserve their specified order; merging pools does not implicitly rerank them. Supported conditions and bounded loops execute on runtime values without an intervening policy call. Decisions requiring semantic interpretation of the returned evidence remain with the policy at the next interaction.

## 3.3 SELECTIVE EVIDENCE PRESENTATION

Execution updates the workspace and returns the selected output and execution status to the policy. The runtime evaluates cell c<sub>t</sub> against the current workspace and fixed corpus:

![Formula block](doc:1cc13f1/tier:flash/page:5/block:13)

where W<sub>t+1</sub> contains the updated bindings and o<sub>t</sub> contains the selected cell output and execution status. Execution follows the specified data dependencies and control flow; failures are reported in the returned status. The history is then extended as

![Formula block](doc:1cc13f1/tier:flash/page:5/block:15)

where ∥ denotes sequence concatenation. Together, H<sub>t+1</sub> and σ(W<sub>t+1</sub>) form the next policy state in Equation (1).

The returned observation is a program-selected view, not a dump of the workspace. The final variable expression chooses the value to expose: in the example, result returns candidate identities and selected source notes, while evidence pool, focus, and grounded remain addressable. The

5

<!-- page 6 of 17 -->

Tencent Yuanbao

displayed row count and note length are choices made by this cell, not fixed interface limits. Later cells may inspect previously omitted fields or apply a new operation to the retained objects. The policy controls how much computation precedes each new observation. If a cell executes n<sub>t</sub> primitive calls, they share one cell-generation decision. A cell can also contain a single call when immediate feedback is needed. The case in Appendix D illustrates all three choices: retaining a merged pool, reprocessing it without retrieval, and exposing only the evidence selected for the current check.

The interface comparison holds search capabilities and candidate-state access constant between PSA and the Tool-based Agent. The Query-based Agent invokes a fixed pipeline. The Tool-based Agent exposes the same five primitives and persistent candidate workspace as PSA, allowing independent calls within one primary stage (retrieve, rerank, or extract) to be batched with filter and dedupe. Dependent primary stages require separate replies because they consume aliases returned by preceding calls. PSA can express those dependencies within a cell and return feedback after the specified computation. The evaluation measures the practical value of this interface as a whole through task success and final-step tokens.

## 4 EXPERIMENTS

We evaluate agent control over candidate processing and evidence presentation using task success and final-step tokens under shared search components. The main results compare the three interfaces across policy backbones. A controlled feedback experiment isolates the effect of exposing additional extracted evidence, and a decision-budget sweep examines sensitivity to interaction limits. Appendix D illustrates candidate reuse, primitive composition, and selective evidence presentation in a trajectory example. Primitive-level resource accounting is reported separately in Appendix C.

## 4.1 EXPERIMENTAL SETUP

**Datasets and evaluation.** We use the full evaluation sets of two complementary deep-search benchmarks: **BrowseComp-Plus** (830 questions), which pairs search-intensive questions with a fixed webpage corpus and supporting-document annotations (Chen et al., 2026), and **InfoSeek-Eval** (300 questions), the held-out InfoSeek split whose questions are synthesized from hierarchical research trees and require resolving interdependent constraints (Xia et al., 2026). For both benchmarks, we assess answer correctness using the respective official evaluation prompt with GLM-5.3-Flash as the judge model, and report the resulting task success rate. We report finalstep tokens as the complete input messages and output tokens of the last decision call, averaged over tasks, with the accounting convention specified in Appendix C. On BrowseComp-Plus, we additionally report Recall using its supporting-document annotations.

**Models and search substrate.** We evaluate all three interfaces with five policy backbones: DeepSeek-V4.1-Flash, Hunyuan-4-Preview, GLM-5.3-Flash, Qwen3.8-Flash, and GPT-5.6-Luna, using the same task set for each backbone–dataset combination. Hunyuan-4-Preview uses non think mode, and GPT-5.6-Luna uses low reasoning effort. The policy chooses search actions and produces the final answer, while all interfaces share a frozen search substrate: Qwen3-Embedding-0.6B retrieval with an exact innerproduct index, Qwen3-Reranker-0.6B reranking, and deterministic passage-level extraction with Qwen3.5-0.8B. Corpora and indices are dataset-specific; component models and primitive implementations are shared across interfaces. GLM-5.3-Flash also serves as the answer judge. Neither policy nor search-component models receive task-specific parameter training.

**Interfaces and budgets.** The Query-based Agent supports multiple parallel search(query) calls per decision, each executing the fixed funnel for one query. The Tool-based Agent exposes PSA’s five primitives and persistent alias workspace, allowing independent calls within one primary stage (retrieve, rerank, or extract) to be batched with filter and dedupe in a turn; dependent primary stages require separate turns to consume previously returned aliases. PSA expresses these dependencies, local collection operations, loops, and conditionals within one restricted-Python cell. All interfaces use the same runtime-enforced 20/10/10 per-call limits: retrieval returns at most 20 documents, reranking retains at most 10, and extraction selects at most 10 passages from the first 10 input candidates; smaller sets are permitted. Each agent receives at most 50 policy decisions

6

<!-- page 7 of 17 -->

Tencent Yuanbao

Table 1: Overall performance on the complete InfoSeek-Eval and BrowseComp-Plus evaluation sets. Methods within each backbone block share the search substrate and per-call funnel. Task success is semantically judged, and Recall measures supporting-document recall on BrowseComp-Plus. Avg. tokens uses the final-step metric in Section 4; values are shown in thousands (K = 1,000), rounded to one decimal place. Parentheses for the Tool-based Agent and PSA give changes from the Query-based Agent: percentage-point differences for task success and Recall, and relative token changes computed before rounding to K (↓ reduction; ↑ increase). Bold marks the best value within each backbone and dataset metric.

**Agent Backbone**

**Method**

**InfoSeek-Eval**

**BrowseComp-Plus**

Task success ↑ Avg. tokens (K) ↓ Task success ↑ Recall ↑ Avg. tokens (K) ↓

![Image block](doc:1cc13f1/tier:flash/page:7/block:8)

<details>
<summary>image content</summary>

81.00        33.9        115.7
83.33 (+2.33)      31.3 (↓7.7%)        118.2 (↑2.2%)
84.67 (+3.67)      27.1 (↓20.1%)        61.9 (↓46.5%)
80.33        15.6        33.2
81.67 (+1.34)      23.2 (↑49.2%)        37.0 (↑11.5%)
82.67 (+2.34)      12.9 (↓16.9%)        20.3 (↓38.9%)
72.67        93.9        141.8
78.33 (+5.66)      73.1 (↓22.1%)        174.8 (↑23.3%)
82.00 (+9.33)      23.5 (↓74.9%)        74.4 (↓47.6%)
77.33        16.9        52.1
77.33 (0.00)      31.1 (↑83.4%)        104.7 (↑101.0%)
79.00 (+1.67)      14.1 (↓17.0%)        38.1 (↓26.8%)
76.33        16.6        52.4
78.00 (+1.67)      29.6 (↑78.6%)        114.3 (↑118.1%)
79.33 (+3.00)      14.5 (↓12.3%)        47.3 (↓9.7%)
Query-based Agent        54.94       59.30
Tool-based Agent        57.71 (+2.77) 62.07 (+2.77)
PSA        62.29 (+7.35) 64.83 (+5.53)
Query-based Agent        44.94       40.02
Tool-based Agent        47.11 (+2.17) 40.99 (+0.97)
PSA        51.08 (+6.14) 41.09 (+1.07)
Query-based Agent        33.37       63.31
Tool-based Agent        23.25 (−10.12) 68.02 (+4.71)
PSA        48.43 (+15.06) 65.82 (+2.51)
Query-based Agent        48.67       43.79
Tool-based Agent        52.89 (+4.22) 46.66 (+2.87)
PSA        52.41 (+3.74) 47.11 (+3.32)
Query-based Agent        57.57       55.63
Tool-based Agent        59.65 (+2.08) 59.48 (+3.85)
PSA        63.06 (+5.49) 65.49 (+9.86)
</details>

DeepSeek-V4.1-Flash

GLM-5.3-Flash

Qwen3.8-Flash

GPT-5.6-Luna

Hunyuan-4-Preview

per task. This budget counts model decisions rather than primitive operations, allowing a PSA cell to compose multiple dependent calls within one decision. Additional runtime details and the PSA prompt are provided in Appendix A.

## 4.2 MAIN RESULTS

**(i) PSA achieves the highest task success for all five backbones on InfoSeek-Eval and four of five on BrowseComp-Plus.** Table 1 summarizes the comparison. On InfoSeek-Eval, its macroaveraged success rate is 81.53%, compared with 77.53% for the Query-based Agent and 79.73% for the Tool-based Agent, yielding gains of 4.00 and 1.80 percentage points. On BrowseComp-Plus, the corresponding rates are 55.45%, 47.90%, and 48.12%. The BrowseComp-Plus exception is GPT-5.6-Luna, for which the Tool-based Agent achieves the highest task success. **(ii) PSA reduces final-step tokens relative to both baselines for every backbone on both benchmarks.** Macro-averaging the relative reductions within each backbone gives savings of 28.3% and 46.3% on InfoSeek-Eval, and 33.9% and 54.5% on BrowseComp-Plus, relative to the Query-based Agent and Tool-based Agent, respectively. For example, on InfoSeek-Eval with Qwen3.8-Flash, PSA reduces final-step tokens from 93.9K to 23.5K relative to the Query-based Agent while increasing task success from 72.67% to 82.00%. Primitive-level accounting for the complete DeepSeek-V4.1-Flash runs (Appendix C) further shows that the gains do not require uniformly increasing search-substrate computation.

**(iii) PSA achieves higher supporting-document Recall than the Query-based Agent across all five backbones.** On BrowseComp-Plus, Table 1 reports macro-averaged Recall of 56.87% for PSA, compared with 52.41% for the Query-based Agent and 55.44% for the Tool-based Agent, corresponding to gains of 4.46 and 1.42 percentage points. PSA has the highest reported Recall for four of five backbones; the exception is Qwen3.8-Flash, where the Tool-based Agent reaches 68.02% versus PSA’s 65.82%. The largest gain over the Query-based Agent occurs with Hunyuan-4-Preview, from 55.63% to 65.49%. Recall measures coverage of annotated supporting documents, complementing answer-level success.

7

<!-- page 8 of 17 -->

Tencent Yuanbao

## 4.3 SELECTIVE EVIDENCE PRESENTATION

**We test PSA’s control over evidence presentation.** Context management matters in long-horizon search (Ye et al., 2025). We run GLM-5.3-Flash once per arm on 128 BrowseComp-Plus tasks sampled without replacement, retaining all pairs. Both arms share the PSA prompt, feedback-format notice, persistent workspace, 20/10/10 funnel, and 50-decision budget. Selected feedback displays the program-selected result; full-view feedback additionally exposes all current-cell extracted rows with complete source notes. Separate calls to the same backbone grade answers with the official evaluation prompt.

![Image block](doc:1cc13f1/tier:flash/page:8/block:4)

<details>
<summary>image content</summary>

Selected feedback     Full-view feedback
113.9
60   45.3   41.4
36.9
50
150
27.9
40
71.6
25
75
20
0
0
0
(a) Task success
(b) Final-step
(c) Returned text
(%)
tokens (K)
(K chars)
</details>

Figure 4: Evidence feedback on 128 paired tasks, comparing program-selected and fullview feedback. Means and per-arm 95% bootstrap CIs; tokens are final-step tokens.

**PSA’s program-selected feedback reduces the evidence volume returned to the policy.** Compared with full-view feedback, selected feedback reduces returned text by 37.2% (paired bootstrap 95% CI: 7.7–56.6%; Figure 4). The point estimates also show 3.91 percentage points higher task success and 24.5% lower final-step tokens (27.9K versus 36.9K). This supports separating retention from presentation: candidates remain reusable without placing every extracted note in the policy’s context.

## 4.4 SENSITIVITY TO DECISION BUDGETS

**We test PSA’s quality–token trade-off across decision budgets.** Budget-aware search calls for evaluation across interaction limits (Sun et al., 2026). We compare the Query-based Agent and PSA on 128 uniformly sampled BrowseComp-Plus tasks with Qwen3.8-Flash at 10, 20, 30, 40, and 50 decisions. Runs at each limit are independent, sharing the budget notice and 20/10/10 funnel. The Querybased Agent supports parallel searches per decision. GLM-5.3-Flash grades answers with the official prompt. Appendix A.3 gives evaluation details and uncertainty estimates.

![Image block](doc:1cc13f1/tier:flash/page:8/block:9)

<details>
<summary>image content</summary>

Query-based Agent      PSA
Final-step tokens (K)
60
Task success (%)
120
50
80
40
40
30
20
0
10   20   30   40   50
10   20   30   40   50
(a) Decision limit
(b) Decision limit
</details>

Figure 5: Decision-budget sensitivity on all 128 sampled tasks. Means over tasks; panel (a) spans 20–60%. Final-step tokens are shown in thousands (K = 1,000).

**PSA achieves higher task success with fewer final-step tokens at decision limits of 30–50.** In Figure 5, PSA exceeds the Query-based Agent’s task success by 11.72–13.28 percentage points at these limits while using 38.3–40.9% fewer final-step tokens (Appendix A.3). PSA achieves higher success at limits of 20–50; at 10, success is 35.16% versus 39.06% for the Query-based Agent. Across the tested limits, the baseline’s task success stays within 31.25–39.06%, while its final-step token use grows from 31.7K to 141.6K. The results support the value of agent-controlled candidate processing: with sufficient decision budgets, PSA attains a quality–token trade-off that additional Query-based Agent decisions do not reproduce on this cohort.

## 5 RELATED WORK

IRCoT and FLARE adapt retrieval to evolving reasoning and anticipated generation (Trivedi et al., 2023; Jiang et al., 2023), within the broader reasoning– action–observation pattern of ReAct (Yao et al., 2022). Search-R1, ReSearch, and R-Search learn reasoning–search policies through reinforcement learning (Jin et al., 2025b; Chen et al., 2025; Zhao et al., 2026), with reward design and search-engine choice affecting training (Jin et al., 2025a). WebThinker and DeepResearcher extend agentic search to web exploration and research (Li et al., 2026; Zheng et al., 2025); Open Data Synthesis for Deep Research and QUEST develop synthetic tasks for training research agents (Xia et al., 2026; Xie et al., 2026). Evaluation spans browsing questions, research reports, and disentangled search capabilities in BrowseComp, DeepResearch

## Iterative retrieval and agentic search.

8

<!-- page 9 of 17 -->

Tencent Yuanbao

Bench, BrowseComp-Plus, and DelegSearchBench (Wei et al., 2025; Du et al., 2026; Chen et al., 2026; Yao et al., 2026). PSA complements these advances by studying the search interface with fixed backbones and shared operators, without task-specific training.

**Candidate processing and evidence management.** PyTerrier makes retrieval pipelines composable (Macdonald & Tonellotto, 2020), while RankGPT and pairwise ranking prompting use LLMs as ranking operators (Sun et al., 2023; Qin et al., 2024). Question’s Gambit pools and reranks searches before the agent loop (Rad et al., 2026). Beyond ranking, WebResearcher consolidates findings into reports, SLIM summarizes long search trajectories, and Argus coordinates searchers through an evidence graph (Qiao et al., 2025; Yen et al., 2025; Zhang et al., 2026b). AgentFold learns multi-scale folding of historical trajectories for proactive context management (Ye et al., 2025). ACE maintains an evolving strategy playbook through generation, reflection, and curation, using execution feedback to update context without changing model parameters (Zhang et al., 2026a). The Context Gathering Decision Process motivates explicit belief states and stopping criteria; LENS localizes evidence under a budget; AnySearch learns budget-adaptive search policies (Kausik et al., 2026; Wang et al., 2026; Sun et al., 2026). PSA focuses on agent-controlled composition of candidate-processing operations: retained candidates can be revisited without placing every intermediate result in context. Its motivating analysis distinguishes evidence available to the pipeline from evidence delivered to the agent.

**Tool use and programmatic search.** Toolformer learns API use (Schick et al., 2023), CodeAct represents actions as executable code (Wang et al., 2024), and ReWOO and LLMCompiler separate planning from tool execution (Xu et al., 2023; Kim et al., 2024). Recursive Language Models extend programmatic execution to long-context reasoning: the model treats input text as an external environment, inspects it through code, and issues recursive model calls on selected portions (Zhang et al., 2025). Separating stored context from observed context is particularly relevant to search, where candidates accumulate across queries and the evidence needed for the next decision changes as the task unfolds. Most directly related, Perplexity’s Search as Code exposes search primitives through an SDK that agents compose using generated Python, with control over intermediate results (Perplexity, 2026). PSA uses local executable cells over persistent candidate collections, with new observations guiding subsequent computation. Our Tool-based Agent shares the workspace and candidate references, allowing an interface-level comparison under shared persistent state.

## 6 CONCLUSION AND FUTURE WORK

Programmatic Search Agent makes executable computations over persistent candidates the unit of search, giving the agent control over primitive composition and evidence presentation. Persistent candidates remain available across cells, allowing new observations to guide their reuse and processing. Our motivating analysis shows that fixed processing can omit useful evidence and that changing its presentation can affect downstream outcomes. Under a shared search substrate, PSA achieves the highest task success for all five backbones on InfoSeek-Eval and four of five on BrowseComp-Plus, with the lowest final-step token counts for all five on both benchmarks. PSA also improves supporting-document Recall over the Query-based Agent for all five backbones. These results support extending agent control beyond query reformulation to candidate processing and evidence pre-sentation.

A promising next step is to improve search-program generation through trajectory-based self-distillation. Self-Distillation Policy Optimization (SDPO) offers a relevant learning principle: use a feedback-conditioned version of the model to supervise its policy (Hubotter et al., 2026). The agent ¨ could reflect on completed trajectories, identify effective candidate-processing strategies, and distill them into reusable search programs. These retrospective summaries and refined programs could serve as privileged information during training, guiding the policy to generate effective cells from the context available at each decision. Candidate programs could be replayed to check executability and task utility before being used as training targets. A teacher conditioned on the retrospective guidance could then supervise a student conditioned only on the corresponding decision-time context. Distilling this guidance back into the policy would aim to improve primitive composition and evidence selection without requiring retrospective information at inference time.

9

<!-- page 10 of 17 -->

Tencent Yuanbao

ETHICS STATEMENT

The research conducted in this paper conforms to the ICLR Code of Ethics.

REPRODUCIBILITY STATEMENT

Implementation and evaluation details are provided in Section 4 and Appendix A. We will release the code and experiment configurations to support reproduction.

LLM USAGE STATEMENT

LLMs assisted with writing, code development, experimental analysis.

REFERENCES

Mingyang Chen, Tianpeng Li, Haoze Sun, Yijie Zhou, Chenzheng Zhu, Haofen Wang, Jeff Z Pan, Wen Zhang, Huajun Chen, Fan Yang, et al. Research: Learning to reason with search for llms via reinforcement learning. arXiv preprint arXiv:2503.19470, 2(3):7, 2025.

Zijian Chen, Xueguang Ma, Shengyao Zhuang, Ping Nie, Kai Zou, Sahel Sharifymoghaddam, Andrew Liu, Joshua Green, Kshama Patel, Ruoxi Meng, et al. Browsecomp-plus: a fair and disentangled evaluation benchmark for deep search agents. In Proceedings of the 64th Annual Meeting of the Association for Computational Linguistics (Volume 1: Long Papers), pp. 22349–22370, 2026.

Mingxuan Du, Benfeng Xu, Chiwei Zhu, Licheng Zhang, Xiaorui Wang, and Zhendong Mao. Deepresearch bench: A comprehensive benchmark for deep research agents. In International Conference on Learning Representations, volume 2026, pp. 42414–42448, 2026.

Jonas Hubotter, Frederike Lubeck, Lejs Behric, Anton Baumann, Marco Bagatella, Daniel Marta,¨ ¨ Ido Hakimi, Idan Shenfeld, Thomas Kleine Buening, Carlos Guestrin, et al. Reinforcement learning via self-distillation. arXiv preprint arXiv:2601.20802, 2026.

Zhengbao Jiang, Frank F Xu, Luyu Gao, Zhiqing Sun, Qian Liu, Jane Dwivedi-Yu, Yiming Yang, Jamie Callan, and Graham Neubig. Active retrieval augmented generation. In Proceedings of the 2023 conference on empirical methods in natural language processing, pp. 7969–7992, 2023.

Bowen Jin, Jinsung Yoon, Priyanka Kargupta, Sercan O Arik, and Jiawei Han. An empirical study on reinforcement learning for reasoning-search interleaved llm agents. arXiv preprint arXiv:2505.15117, 2025a.

Bowen Jin, Hansi Zeng, Zhenrui Yue, Jinsung Yoon, Sercan Arik, Dong Wang, Hamed Zamani, and Jiawei Han. Search-r1: Training llms to reason and leverage search engines with reinforcement learning. arXiv preprint arXiv:2503.09516, 2025b.

Chinmaya Kausik, Adith Swaminathan, and Nathan Kallus. The context gathering decision process: A pomdp framework for agentic search. arXiv preprint arXiv:2605.07042, 2026.

Sehoon Kim, Suhong Moon, Ryan Tabrizi, Nicholas Lee, Michael W. Mahoney, Kurt Keutzer, and Amir Gholami. An LLM compiler for parallel function calling. In Proceedings of the 41st International Conference on Machine Learning, volume 235 of Proceedings of Machine Learning Research, pp. 24370–24391. PMLR, 2024. URL [https://proceedings.mlr.press/v235/kim24y.html](https://proceedings.mlr.press/v235/kim24y.html).

Xiaoxi Li, Jiajie Jin, Guanting Dong, Hongjin Qian, Yongkang Wu, Ji-Rong Wen, Yutao Zhu, and Zhicheng Dou. Webthinker: Empowering large reasoning models with deep research capability. Advances in Neural Information Processing Systems, 38:120091–120131, 2026.

Craig Macdonald and Nicola Tonellotto. Declarative experimentation in information retrieval using pyterrier. In Proceedings of the 2020 ACM SIGIR on International Conference on Theory of Information Retrieval, pp. 161–168, 2020.

10