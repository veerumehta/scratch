# Knowledge Hub Reasoning API — Acra Guide

How to use the Knowledge Hub Reasoning API on **Acra staging** from Postman. It covers setup, where each ID comes from, how a loan's data is laid out, and step-by-step recipes for the common tasks: viewing JTBD results, querying entities and creating entities.

| | |
|---|---|
| **Environment** | Acra staging |
| **Base URL** | `https://staging-gw.acra.jazzx.co` |
| **API prefix** | `/knowledge_hub/api/v1` |
| **Auth** | Bearer token (`Authorization: Bearer <token>`) |

---

## 1. What's in the package

| File | What it is |
|---|---|
| `Acra_Knowledge_Hub_Reasoning_API.postman_collection.json` | All Knowledge Hub Reasoning API requests, set up for Acra |
| `Acra_staging.postman_environment.json` | Environment with the Acra base URL and empty slots for your token and IDs |
| `Acra_Knowledge_Hub_API_Guide.md` | This guide |

The collection has eight folders:

| Folder | Use it for |
|---|---|
| **Entities** | Reading, creating, updating and deleting loan data (findings, conditions, documents, loan entities). **This is the main folder you'll use.** |
| **Ontologies** | The JSON schemas that define each entity type. You'll mostly *read* these to get an `ontology_id`. |
| **Collections** | Listing collections (one collection = one loan) |
| **Policies** | Rego policies |
| **Bundle Management** | Rebuilding the OPA policy bundle |
| **Config** | Global configuration entries |
| **Misc** | Index creation and document upload |
| **Taxonomies** | Viewing the document-classification taxonomies (read-only) |

> ⚠️ Every request that changes or deletes data (all `PATCH`, all `DELETE`, the create requests, the bundle rebuild and the config writes) has a warning in its Postman description. Those requests write to shared Acra staging data, so check the IDs before you press **Send**.

---

## 2. Setup (one time)

1. **Import both files.** In Postman, go to **Import**, then drag in the collection file and the environment file.
2. **Select the environment.** In the environment dropdown at the top right, choose **Acra staging**.
3. **Add your token.** Open the **Acra staging** environment and paste your bearer token into the **Current value** of `AUTH_TOKEN`. Paste only the token itself, without the word `Bearer`, because every request already adds it.
4. **Set the loan.** Paste the loan's collection ID into `collection_id`.
5. **Test it.** Run **Entities → Get All Entities**. You should get back a list containing the loan's `LoanFindingsSummary`.

### Token expiry

The bearer token is short-lived. Treat it as lasting **about 5 minutes**; the exact lifetime hasn't been confirmed yet. If requests that were working start failing with an authorization error, get a new token and paste it into `AUTH_TOKEN` again.

`AUTH_TOKEN` is a **secret** variable. Keep it in **Current value** only, which stays on your machine, and never put it in **Initial value**, which is shared if the environment is exported or synced.

---

## 3. Environment variables

| Variable | What it is | Where it comes from |
|---|---|---|
| `BASE_URL` | Acra gateway | Pre-filled: `https://staging-gw.acra.jazzx.co` |
| `AUTH_TOKEN` | Your bearer token | You paste it in (see above) |
| `collection_id` | The loan you're working on (one collection per loan) | You already know it |
| `project_id` | Project that the loan's entities belong to | See [4.1](#41-project_id) |
| `ontology_id` | Schema for the entity type you're creating or reading | See [4.2](#42-ontology_id) |
| `entity_id` | The entity you want to read, update or delete | See [4.3](#43-entity_id) |
| `policy_id` | A policy (Policies folder only) | Set automatically by **Create Policy**, or copy from **Get All Policies** |
| `config_id` | A global config entry (Config folder only) | Copy `id` from **Get config** |
| `taxonomy_id` | A document-classification taxonomy (Taxonomies folder only) | See [6.6](#66-view-taxonomies) |

---

## 4. Finding the IDs

### 4.1 `project_id`

Every entity in a loan has the same `project_id`, so you can copy it from any existing entity in that loan:

1. Run **Entities → Get All Entities**. It is already filtered to your `collection_id`.
2. In the response, copy the `project_id` value from any item.
3. Paste it into the environment's `project_id`.

### 4.2 `ontology_id`

Each `entity_type` (Finding, Condition, LoanCore and so on) has its own ontology. There are two ways to get one.

**Option A: copy it from an existing entity of the same type (easiest).**
Run **Get All Entities** with `entity_type eq '<Type>'` (see [6.4](#64-query-reference)) and copy `ontology_id` from any result.

**Option B: look it up by ontology name.**
Run **Ontologies → Get All Ontologies**, turn on the disabled `odata_query` parameter, and set it to:

```
name eq '<ontology name>'
```

Copy the `id` from the result.

### 4.3 `entity_id`

- **For an existing entity:** copy the top-level `id` from a **Get All Entities** result.
- **For an entity you just created:** **Create Entity** saves the new ID to `entity_id` for you, so the next Get, Update or Delete uses it.
- **For a finding referenced from the summary:** see [5.2](#52-how-the-ids-link-together).

> **Use the top-level `id`, not `json_value.id`.** On some entity types, such as Finding, the two are different. Every link between entities (`active_finding`, `condition_ids`, `finding_id`) points to the **top-level `id`**.

---

## 5. How a loan's data is organised

### 5.1 Entity types in a loan

Every entity has the same envelope. The actual business data is inside `json_value`:

```json
{
  "id": "<entity id — use this one>",
  "name": "finding_LPE-BIZ-CONSUMER_2ca94268",
  "entity_type": "Finding",
  "collection_id": "<loan's collection id>",
  "project_id": "<project id>",
  "ontology_id": "<schema id for this entity_type>",
  "json_value": { "...": "the entity's data, shaped by its ontology" },
  "metadata": { "created_by_process_id": "..." },
  "use_blob_storage": false,
  "pending_cleanup": false,
  "deleted_at": null,
  "created_by": "...", "updated_by": "...",
  "created_at": "...", "updated_at": "..."
}
```

These are the entity types in a reasoned Acra loan. The counts come from loan CLZ 3522966 and are only an example.

| `entity_type` | Count | What it holds |
|---|---|---|
| `LoanFindingsSummary` | 1 | **Start here.** One row per JTBD, giving its current status, active finding and conditions, plus overall counts |
| `Finding` | 108 | The result of evaluating one JTBD: status, facts, observations, policy refs, loan metrics |
| `Condition` | 23 | A condition raised by a finding (title, status, timing, responsible party) |
| `FindingSet` | 1 | The full set of findings from one reasoning run |
| `MergedConditionSet` | 1 | Conditions after merging and deduplication |
| `ClassifiedDocument` | 112 | A classified section of an uploaded document |
| `SourceDocument` | 1 | The original uploaded file |
| `LoanDocumentScope` | 1 | Which documents were in scope for each run |

Loan entities such as `LoanCore`, `LoanDetails`, `Borrower`, `SubjectProperty` and `LoanApplication` are also stored as entities in the same collection.

### 5.2 How the IDs link together

```
LoanFindingsSummary.json_value
 ├─ summary.counts            → { pass, fail, conditional }
 ├─ summary.current_status    → overall loan status
 └─ items[]                   → one per JTBD
     ├─ jtbd_mnemonic         → e.g. "LPE-BIZ-CONSUMER"
     ├─ active_finding_status → PASS / FAIL / CONDITIONAL / NOT_APPLICABLE
     ├─ finding_category      → e.g. "loan_program_eligibility"
     ├─ active_finding ───────────────► Finding (top-level id)
     │                                    json_value: mnemonic, jtbd_id, status, title,
     │                                    facts, observations, policy_ref, loan_metrics
     └─ condition_ids[] ──────────────► Condition (top-level id)
                                          json_value.finding_id ──► back to the Finding
```

---

## 6. Common tasks

### 6.1 See JTBD results for a loan

1. Set `collection_id` in the environment.
2. Run **Entities → Get All Entities**. It is already filtered to `entity_type eq 'LoanFindingsSummary'`.
3. In the response, look at `json_value`:
   - `summary` gives the overall status and the pass, fail and conditional counts.
   - `items[]` gives one row per JTBD, with its `jtbd_mnemonic` and `active_finding_status`.

To read the detail behind one JTBD:

4. Copy that row's `active_finding` value and paste it into `entity_id`.
5. Run **Entities → Get Entity by ID**. You get the full Finding: `title`, `status`, `facts`, `observations`, `policy_ref`, `loan_metrics` and `evaluated_jtbd_requirement`.
6. For any of its conditions, paste each ID from that row's `condition_ids` into `entity_id` and run **Get Entity by ID** again.

### 6.2 List everything of one type in a loan

In **Get All Entities**, change the `odata_query` value. Examples:

| You want | `odata_query` |
|---|---|
| All entities in the loan | `collection_id eq '{{collection_id}}'` |
| All findings | `collection_id eq '{{collection_id}}' and entity_type eq 'Finding'` |
| All conditions | `collection_id eq '{{collection_id}}' and entity_type eq 'Condition'` |
| The JTBD summary | `collection_id eq '{{collection_id}}' and entity_type eq 'LoanFindingsSummary'` |
| Classified documents | `collection_id eq '{{collection_id}}' and entity_type eq 'ClassifiedDocument'` |

### 6.3 Create an entity

**Before you start,** set `collection_id`, `project_id` (from [4.1](#41-project_id)) and `ontology_id` (from [4.2](#42-ontology_id), for the type you're creating).

**Steps:**

1. Open **Entities → Create Entity**.
2. Fill in the body:

```json
{
    "name": "LoanCore_{{$guid}}",
    "collection_id": "{{collection_id}}",
    "project_id": "{{project_id}}",
    "ontology_id": "{{ontology_id}}",
    "entity_type": "LoanCore",
    "use_blob_storage": false,
    "json_value": {
        "loan_number": "3522966",
        "loan_purpose": "RefinanceRateAndTerm",
        "...": "..."
    }
}
```

| Field | Notes |
|---|---|
| `name` | Any readable name. `{{$guid}}` adds a random suffix so names don't clash. |
| `entity_type` | Must match the ontology you picked |
| `json_value` | The data itself. The server **validates it against the ontology schema**, so it must use that schema's field names and allowed values. Run **Ontologies → Get Ontology by ID** to see the schema. |
| `id`, `created_at`, `updated_at` | **Don't send these.** The server fills them in. |

3. Press **Send**. A successful create returns **201**, and the new entity's ID is saved to `entity_id`.
4. Check the result by running **Get Entity by ID**.

> When one entity refers to another (for example, a `LoanApplication` that points to its `LoanCore` and `Borrower` entities), create the referenced entities first. Then put their IDs into the referring entity's `json_value`.

### 6.4 Query reference

**Get All** requests (entities, ontologies, policies) take these query parameters:

| Parameter | Meaning | Example |
|---|---|---|
| `skip` | Number of records to skip (paging) | `0` |
| `limit` | Maximum number of records to return | `1000` |
| `odata_query` | Filter expression | `collection_id eq '...' and entity_type eq 'Finding'` |
| `orderby` (entities) / `order_by` (ontologies, policies) | Field to sort by | `updated_at`, `created_at` |
| `order_direction` | `asc` or `desc` | `desc` |

**Filters confirmed so far:** `collection_id`, `entity_type` and `name`, using `eq` and combined with `and`. Filtering on fields *inside* `json_value` hasn't been confirmed.

### 6.5 Update or delete an entity

- **Update Entity** (`PATCH`) sends a new `json_value` for the entity in `entity_id`. The example body in the collection is a `LoanFindingsSummary` from a different loan, so **replace it before sending**. The safe way:
  1. Run **Get Entity by ID**.
  2. Copy the whole `json_value`.
  3. Edit the fields you need.
  4. Send the full `json_value` back.
- **Delete Entity** removes the entity in `entity_id`. Check that variable before sending.

### 6.6 View taxonomies

A taxonomy is the tree of document types that imdoc classifies a loan's documents into. ACRA has its own taxonomy, named `imdoc-acra`, alongside the default `imdoc-mortgage`. Each taxonomy has numbered versions (1.0.0, 1.1.0, …), and exactly one version is live at a time. Everything in the **Taxonomies** folder is read-only.

**Find a taxonomy and its live content:**

1. Run **Taxonomies → Get All Taxonomies**. It is pre-filtered with the query parameter `name=imdoc-acra`. Disable `name` to list every taxonomy.

   > The taxonomy list does **not** accept `odata_query`, `orderby` or `order_direction`. Sending any of them returns `"odata_query, orderby and order_direction are no longer supported; filter with name"`. Use the `name` parameter instead.
2. Copy the taxonomy's `id` into the environment's `taxonomy_id`.
3. Run **Get Active Taxonomy Version** to see the live version. Its content holds the YAML tree files: `root.yaml` plus one file per category.
4. Run **Get Published Taxonomy Versions** to see every published version.

**See which taxonomy a loan's documents were classified with:**

1. Set `collection_id`.
2. Run **Taxonomies → Get Classified Documents (taxonomy used)**.
3. Each document's `metadata` records the taxonomy it was classified against:

```json
"metadata": {
  "taxonomy_id": "<taxonomy id>",
  "taxonomy_source": "knowledge_hub",
  "taxonomy_version": "1.0.0",
  "taxonomy_version_id": "<version id>"
}
```

4. To see that taxonomy, paste its `taxonomy_id` into the environment and run **Get Active Taxonomy Version**. If `taxonomy_version` doesn't match the live version, the documents were classified against an older version; **Get Published Taxonomy Versions** lists them all.

Uploading or updating a taxonomy is covered in *Uploading the ACRA taxonomy to Knowledge Hub*. Those write requests are not in this collection.

---

## 7. Endpoint reference

All paths are relative to `{{BASE_URL}}/knowledge_hub/api/v1`.

| Folder | Request | Method | Path |
|---|---|---|---|
| Entities | Create Entity | POST | `/reasoning/entities` |
| Entities | Get All Entities | GET | `/reasoning/entities` |
| Entities | Get Entity by ID | GET | `/reasoning/entities/{entity_id}` |
| Entities | Update Entity | PATCH | `/reasoning/entities/{entity_id}` |
| Entities | Delete Entity | DELETE | `/reasoning/entities/{entity_id}` |
| Ontologies | Create Ontology | POST | `/reasoning/ontologies` |
| Ontologies | Upload Ontology from File | POST | `/reasoning/ontologies/upload` |
| Ontologies | Get All Ontologies | GET | `/reasoning/ontologies` |
| Ontologies | Get Ontology by ID | GET | `/reasoning/ontologies/{ontology_id}` |
| Ontologies | Update Ontology | PATCH | `/reasoning/ontologies/{ontology_id}` |
| Ontologies | Delete Ontology | DELETE | `/reasoning/ontologies/{ontology_id}` |
| Policies | Create Policy | POST | `/reasoning/policies` |
| Policies | Get All Policies | GET | `/reasoning/policies` |
| Policies | Get Policy by ID | GET | `/reasoning/policies/{policy_id}` |
| Policies | Update Policy | PATCH | `/reasoning/policies/{policy_id}` |
| Policies | Delete Policy | DELETE | `/reasoning/policies/{policy_id}` |
| Bundle Management | Update OPA Policy Bundle | POST | `/reasoning/update-bundle` |
| Collections | Get all collections | GET | `/collections` |
| Collections | Delete collection | DELETE | `/collections/{collection_id}` |
| Misc | Create Index | POST | `/reasoning/indexes/async` |
| Misc | Upload Documents | POST | `/collections/{collection_id}/newdocuments` |
| Config | Get config | GET | `/global-config/` |
| Config | Patch config | PATCH | `/global-config/{config_id}` |
| Config | Add Config | POST | `/global-config/` |
| Taxonomies | Get All Taxonomies | GET | `/taxonomies/?name=<name>` |
| Taxonomies | Get Active Taxonomy Version | GET | `/taxonomies/{taxonomy_id}/versions/active` |
| Taxonomies | Get Published Taxonomy Versions | GET | `/taxonomies/{taxonomy_id}/versions?status=published` |
| Taxonomies | Get Classified Documents (taxonomy used) | GET | `/reasoning/entities` (filtered to `ClassifiedDocument`) |

---

## 8. Changes from the original collection

This export is based on the shared **Knowledge Hub - Reasoning API** collection, with these fixes:

| Change | Why |
|---|---|
| Added the missing `/knowledge_hub/api/v1` prefix to Upload Ontology from File, Delete Ontology, all five Policies requests and Update OPA Policy Bundle | Those paths were wrong |
| Changed **Create Index** and **Upload Documents** to use `{{BASE_URL}}` | They pointed at other environments (`demo-gw`, `staging-gw.jazzx.co`) |
| Removed a saved bearer token, browser headers and a local file path from **Upload Documents** | It contained another user's credentials |
| Replaced the hardcoded collection ID in **Get All Entities** with `{{collection_id}}` | It pointed to another environment's loan |
| Rewrote the **Create Entity** body as a template using environment variables, without `id`, `created_at` or `updated_at` | The server fills those in |
| Removed `id`, `created_at` and `updated_at` from the **Add Config** body | Same reason |
| Added a ⚠️ warning to every request that writes data | Safety |
| Added a read-only **Taxonomies** folder and a `taxonomy_id` environment variable | So you can see the taxonomies and which one a loan's documents used |

The folder and request structure is otherwise unchanged. **Misc → New Request** was an empty placeholder in the original and has been kept as it is.

---

## 9. Not yet confirmed

- The exact bearer token lifetime (about 5 minutes for now).
- Whether **Update Entity** merges the fields you send or replaces the whole `json_value`. Until this is confirmed, always send the full `json_value`.
- Which of `orderby` and `order_by` the server accepts on each endpoint. The collection keeps the original spelling on each request.
- Whether `odata_query` can filter on fields inside `json_value`.
- The ontology names on Acra for each entity type. Until these are confirmed, use Option A in [4.2](#42-ontology_id).
- Whether `imdoc-acra` has been uploaded to Acra staging, and the exact shape of the taxonomy responses. The taxonomy endpoints come from the upload guide, which tested them on dev-daily, not Acra.
