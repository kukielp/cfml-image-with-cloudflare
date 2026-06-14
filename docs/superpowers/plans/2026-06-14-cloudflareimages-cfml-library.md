# cloudflareimages CFML Library — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a drop-in CFML library that wraps Cloudflare Workers AI image generation (text-to-image, img2img, inpaint, model discovery), with a credit-free TestBox suite.

**Architecture:** Layered facade. `CloudflareImages.cfc` delegates to a swappable `Transport` (the only place `cfhttp` lives — the test seam), a `ResponseNormalizer` (hides raw-bytes vs base64-JSON), a `GenerationResult` value object, and a `ModelCatalog` (lists + validates against Cloudflare's model schema). All unit tests inject a `FakeTransport` so none hit Cloudflare.

**Tech Stack:** Lucee 7 (running in the existing docker dev container), TestBox 5 (vendored, dev-only), Cloudflare Workers AI REST API.

---

## Important environment notes

- The dev container is already built. Everything in this plan lives **under `www/`**, which is already bind-mounted to `/var/www` (the Lucee webroot). This deliberately keeps a **single** bind mount — nested directory/file mounts on Docker Desktop are fragile (we hit that earlier). So the drop-in library folder is `www/cloudflareimages/` (this is the folder consumers copy).
- Components resolve by dotted path from the webroot: `cloudflareimages.*`, `tests.*`, `testbox.*`. An `Application.cfc` pins explicit mappings to be safe.
- Tests run in-container and are viewed from the host at `http://localhost/tests/runner.cfm`. Server-side `cfhttp` integration tests call `http://localhost:8888` (Tomcat directly, bypassing nginx admin rules).
- This is **not yet a git repo**. Task 1 initializes it so the "Commit" steps work.

## File structure

```
www/
  Application.cfc                         mappings + app name
  index.cfm                               (existing demo)
  cloudflareimages/                       THE DROP-IN LIBRARY (consumers copy this)
    CloudflareImages.cfc                  facade / public API
    Transport.cfc                         only place cfhttp lives
    ResponseNormalizer.cfc                raw-bytes vs base64-JSON -> GenerationResult
    GenerationResult.cfc                  value object
    ModelCatalog.cfc                      list + validate models
  tests/
    runner.cfm                            TestBox runner (json/text reporter)
    doubles/FakeTransport.cfc             records request, returns canned response
    fixtures/raw-image.cfm                serves a PNG (Transport integration test)
    fixtures/flux.cfm                     serves Flux-style JSON
    specs/GenerationResultSpec.cfc
    specs/ResponseNormalizerSpec.cfc
    specs/TransportSpec.cfc
    specs/ModelCatalogSpec.cfc
    specs/CloudflareImagesSpec.cfc
    specs/LiveSmokeSpec.cfc               env-gated, skipped without real creds
  testbox/                                vendored TestBox (gitignored)
scripts/install-testbox.sh                vendors TestBox into www/testbox
.env.example
.gitignore
```

**Shared test constant** — a 1×1 PNG, used as canned image bytes throughout:
`iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==`

---

## Task 1: Repo + test harness bootstrap

**Files:**
- Create: `.gitignore`, `.env.example`, `scripts/install-testbox.sh`, `www/Application.cfc`, `www/tests/runner.cfm`, `www/tests/specs/SanitySpec.cfc`

- [ ] **Step 1: Initialize git and ignore secrets + vendored deps**

Create `.gitignore`:
```
.env
www/testbox/
*.log
```

Run:
```bash
cd /Users/paul/workspace/cfml-image && git init && git add -A && git commit -m "chore: existing Lucee 7 dev container"
```
Expected: a first commit succeeds.

- [ ] **Step 2: Add credential template**

Create `.env.example`:
```
CLOUDFLARE_ACCOUNT_ID=your_account_id_here
CLOUDFLARE_API_TOKEN=your_api_token_here
```

- [ ] **Step 3: Vendor TestBox**

Create `scripts/install-testbox.sh`:
```bash
#!/usr/bin/env bash
set -euo pipefail
VERSION="5.4.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/www"
curl -fsSL -o testbox.zip "https://downloads.ortussolutions.com/ortussolutions/testbox/${VERSION}/testbox-${VERSION}.zip"
rm -rf testbox _tb_tmp
mkdir _tb_tmp && unzip -q testbox.zip -d _tb_tmp
if [ -d "_tb_tmp/testbox" ]; then mv _tb_tmp/testbox testbox; else mv _tb_tmp testbox; fi
rm -rf testbox.zip _tb_tmp
echo "TestBox ${VERSION} vendored to www/testbox"
```

Run:
```bash
chmod +x scripts/install-testbox.sh && ./scripts/install-testbox.sh && ls www/testbox/system/BaseSpec.cfc
```
Expected: prints the vendored message and lists `www/testbox/system/BaseSpec.cfc`.

- [ ] **Step 4: Pin Lucee mappings**

Create `www/Application.cfc`:
```cfc
component {
    this.name = "cfmlimage";
    this.mappings[ "/testbox" ]          = expandPath( "/testbox" );
    this.mappings[ "/tests" ]            = expandPath( "/tests" );
    this.mappings[ "/cloudflareimages" ] = expandPath( "/cloudflareimages" );
}
```

- [ ] **Step 5: Create the TestBox runner**

Create `www/tests/runner.cfm`:
```cfm
<cfscript>
    reporterName = url.reporter ?: "json";
    tb = new testbox.system.TestBox( directory = { mapping = "tests.specs", recurse = true } );
    writeOutput( tb.run( reporter = reporterName ) );
</cfscript>
```

- [ ] **Step 6: Add a sanity spec (proves the harness runs)**

Create `www/tests/specs/SanitySpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {
    function run() {
        describe( "harness", function() {
            it( "runs TestBox", function() {
                expect( 1 + 1 ).toBe( 2 );
            } );
        } );
    }
}
```

- [ ] **Step 7: Run the suite and verify it passes**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `pass 1 fail 0 error 0`

- [ ] **Step 8: Commit**

```bash
git add -A && git commit -m "test: bootstrap TestBox harness, env template, mappings"
```

---

## Task 2: GenerationResult value object

**Files:**
- Create: `www/cloudflareimages/GenerationResult.cfc`
- Test: `www/tests/specs/GenerationResultSpec.cfc`

- [ ] **Step 1: Write the failing test**

Create `www/tests/specs/GenerationResultSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function run() {
        describe( "GenerationResult", function() {
            it( "exposes binary, mime type and model", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin, "image/png", "@cf/test" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getMimeType() ).toBe( "image/png" );
                expect( r.getModel() ).toBe( "@cf/test" );
            } );

            it( "round-trips to base64", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin );
                expect( r.toBase64() ).toBe( binaryEncode( bin, "base64" ) );
            } );

            it( "writes the bytes to a file", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin );
                var path = getTempDirectory() & "gr_test.png";
                r.toFile( path );
                expect( fileExists( path ) ).toBeTrue();
                fileDelete( path );
            } );
        } );
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: errors > 0 (GenerationResult.cfc does not exist).

- [ ] **Step 3: Write minimal implementation**

Create `www/cloudflareimages/GenerationResult.cfc`:
```cfc
component {

    function init( required any binary, string mimeType = "image/png", string model = "" ) {
        variables.binary   = arguments.binary;
        variables.mimeType = arguments.mimeType;
        variables.model    = arguments.model;
        return this;
    }

    function getBinary() {
        return variables.binary;
    }

    function getMimeType() {
        return variables.mimeType;
    }

    function getModel() {
        return variables.model;
    }

    function toBase64() {
        return binaryEncode( variables.binary, "base64" );
    }

    function toFile( required string path ) {
        fileWrite( arguments.path, variables.binary );
        return arguments.path;
    }

}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0` (pass count increased by 3).

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: GenerationResult value object"
```

---

## Task 3: FakeTransport test double + fixtures

**Files:**
- Create: `www/tests/doubles/FakeTransport.cfc`, `www/tests/fixtures/raw-image.cfm`, `www/tests/fixtures/flux.cfm`

- [ ] **Step 1: Create the FakeTransport double**

Create `www/tests/doubles/FakeTransport.cfc`:
```cfc
component {

    function init() {
        variables.nextResponse = { statusCode: 200, contentType: "image/png", body: "" };
        variables.lastRequest  = {};
        variables.callCount    = 0;
        return this;
    }

    function setResponse( required struct response ) {
        variables.nextResponse = arguments.response;
        return this;
    }

    function getLastRequest() {
        return variables.lastRequest;
    }

    function getCallCount() {
        return variables.callCount;
    }

    function send( required string method, required string url, struct headers = {}, any body = "" ) {
        variables.callCount++;
        variables.lastRequest = {
            method : arguments.method,
            url    : arguments.url,
            headers: arguments.headers,
            body   : arguments.body
        };
        return variables.nextResponse;
    }

}
```

- [ ] **Step 2: Create the raw-image fixture (for the Transport integration test)**

Create `www/tests/fixtures/raw-image.cfm`:
```cfm
<cfscript>
    bin = binaryDecode( "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==", "base64" );
    cfcontent( type = "image/png", variable = bin );
</cfscript>
```

- [ ] **Step 3: Create the Flux JSON fixture**

Create `www/tests/fixtures/flux.cfm`:
```cfm
<cfscript>
    cfcontent( type = "application/json" );
    writeOutput( serializeJSON( {
        "success": true,
        "result" : { "image": "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==" }
    } ) );
</cfscript>
```

- [ ] **Step 4: Verify the suite still passes (no new specs yet)**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0`

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "test: FakeTransport double and HTTP fixtures"
```

---

## Task 4: ResponseNormalizer

**Files:**
- Create: `www/cloudflareimages/ResponseNormalizer.cfc`
- Test: `www/tests/specs/ResponseNormalizerSpec.cfc`

- [ ] **Step 1: Write the failing test**

Create `www/tests/specs/ResponseNormalizerSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function run() {
        describe( "ResponseNormalizer", function() {

            it( "normalizes raw PNG bytes (SDXL-style)", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) };
                var r = n.normalize( resp, "@cf/sdxl" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getMimeType() ).toBe( "image/png" );
                expect( r.getModel() ).toBe( "@cf/sdxl" );
            } );

            it( "normalizes base64 JSON (Flux-style) into identical shape", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "application/json",
                             body: serializeJSON( { "success": true, "result": { "image": PNG } } ) };
                var r = n.normalize( resp, "@cf/flux" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getBinary() ).toBe( binaryDecode( PNG, "base64" ) );
            } );

            it( "throws APIError on success:false", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "application/json",
                             body: serializeJSON( { "success": false, "errors": [ { "code": 7000, "message": "no route" } ] } ) };
                expect( function() { n.normalize( resp, "@cf/x" ); } ).toThrow( type = "CloudflareImages.APIError" );
            } );

        } );
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: errors > 0 (ResponseNormalizer.cfc does not exist).

- [ ] **Step 3: Write minimal implementation**

Create `www/cloudflareimages/ResponseNormalizer.cfc`:
```cfc
component {

    function normalize( required struct response, required string model ) {
        var ct   = lCase( arguments.response.contentType ?: "" );
        var body = arguments.response.body;

        // JSON response: either an error envelope or a base64 image (Flux)
        if ( findNoCase( "application/json", ct ) || ( isSimpleValue( body ) && len( body ) && isJSON( body ) ) ) {
            var data = deserializeJSON( body );

            if ( structKeyExists( data, "success" ) && data.success IS false ) {
                var err = ( structKeyExists( data, "errors" ) && isArray( data.errors ) && arrayLen( data.errors ) )
                    ? data.errors[ 1 ] : { "code": 0, "message": "Unknown Cloudflare error" };
                throw(
                    type         = "CloudflareImages.APIError",
                    message      = "Cloudflare API error: " & ( err.message ?: "" ),
                    extendedinfo = serializeJSON( { "code": err.code ?: 0, "message": err.message ?: "", "raw": data } )
                );
            }

            var b64 = "";
            if ( structKeyExists( data, "result" ) && isStruct( data.result ) && structKeyExists( data.result, "image" ) ) {
                b64 = data.result.image;
            }
            if ( !len( b64 ) ) {
                throw( type = "CloudflareImages.APIError", message = "Cloudflare response contained no image",
                       extendedinfo = serializeJSON( data ) );
            }
            return new GenerationResult( binaryDecode( b64, "base64" ), "image/png", arguments.model );
        }

        // Raw binary image response
        if ( isBinary( body ) ) {
            return new GenerationResult( body, ( len( ct ) ? ct : "image/png" ), arguments.model );
        }

        throw( type = "CloudflareImages.APIError", message = "Unexpected Cloudflare response",
               extendedinfo = serializeJSON( { "contentType": ct } ) );
    }

}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0`

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: ResponseNormalizer hides raw-bytes vs base64-JSON"
```

---

## Task 5: Transport (the real cfhttp wrapper)

**Files:**
- Create: `www/cloudflareimages/Transport.cfc`
- Test: `www/tests/specs/TransportSpec.cfc`

This is the one component verified with a real (in-container, localhost) HTTP call rather than a fake — that is the point of Transport.

- [ ] **Step 1: Write the failing test**

Create `www/tests/specs/TransportSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {
    function run() {
        describe( "Transport", function() {

            it( "returns binary body + content type for an image response", function() {
                var t = new cloudflareimages.Transport();
                var resp = t.send( "GET", "http://localhost:8888/tests/fixtures/raw-image.cfm", {} );
                expect( resp.statusCode ).toBe( 200 );
                expect( resp.contentType ).toInclude( "image/png" );
                expect( isBinary( resp.body ) ).toBeTrue();
            } );

            it( "returns JSON string body for a JSON response", function() {
                var t = new cloudflareimages.Transport();
                var resp = t.send( "GET", "http://localhost:8888/tests/fixtures/flux.cfm", {} );
                expect( resp.statusCode ).toBe( 200 );
                expect( resp.contentType ).toInclude( "application/json" );
                expect( isJSON( resp.body ) ).toBeTrue();
            } );

            it( "throws TransportError on connection failure", function() {
                var t = new cloudflareimages.Transport();
                expect( function() {
                    t.send( "GET", "http://localhost:9", {} );
                } ).toThrow( type = "CloudflareImages.TransportError" );
            } );

        } );
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: errors > 0 (Transport.cfc does not exist).

- [ ] **Step 3: Write minimal implementation**

Create `www/cloudflareimages/Transport.cfc`:
```cfc
component {

    function send( required string method, required string url, struct headers = {}, any body = "" ) {
        var httpResult = "";

        cfhttp( method = arguments.method, url = arguments.url, result = "httpResult", timeout = 120, getasbinary = "auto" ) {
            for ( var name in arguments.headers ) {
                cfhttpparam( type = "header", name = name, value = arguments.headers[ name ] );
            }
            if ( ( isSimpleValue( arguments.body ) && len( arguments.body ) ) || isBinary( arguments.body ) ) {
                cfhttpparam( type = "body", value = arguments.body );
            }
        }

        var statusText = httpResult.statusCode ?: "";
        var code = val( listFirst( statusText, " " ) );
        if ( code EQ 0 ) {
            throw(
                type         = "CloudflareImages.TransportError",
                message      = "HTTP transport failure: " & statusText,
                extendedinfo = serializeJSON( { "url": arguments.url, "status": statusText } )
            );
        }

        return {
            statusCode : code,
            contentType: httpResult.mimetype ?: "",
            body       : httpResult.fileContent
        };
    }

}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0`. If the connection-failure case is slow, that is the cfhttp timeout — acceptable.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: Transport wraps cfhttp (the test seam)"
```

---

## Task 6: ModelCatalog (list + validate)

**Files:**
- Create: `www/cloudflareimages/ModelCatalog.cfc`
- Test: `www/tests/specs/ModelCatalogSpec.cfc`

- [ ] **Step 1: Write the failing test**

Create `www/tests/specs/ModelCatalogSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {

    function modelsBody() {
        return serializeJSON( {
            "success": true,
            "result" : [
                {
                    "name"       : "@cf/test/model",
                    "task"       : "Text-to-Image",
                    "description": "test model",
                    "schema"     : { "input": { "properties": {
                        "prompt": { "type": "string" },
                        "width" : { "type": "integer", "minimum": 256, "maximum": 2048 }
                    } } }
                }
            ]
        } );
    }

    function run() {
        describe( "ModelCatalog", function() {

            it( "lists text-to-image models", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                var models = c.listTextToImageModels();
                expect( models ).toBeArray();
                expect( models[ 1 ].name ).toBe( "@cf/test/model" );
            } );

            it( "caches the model list (one transport call)", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                c.listTextToImageModels();
                c.listTextToImageModels();
                expect( fake.getCallCount() ).toBe( 1 );
            } );

            it( "validate() passes for known params", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                c.validate( "@cf/test/model", { "prompt": "a cat", "width": 512 } );
                expect( true ).toBeTrue(); // no throw
            } );

            it( "validate() throws on missing prompt", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "width": 512 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

            it( "validate() throws on unknown param", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "prompt": "x", "bogus": 1 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

            it( "validate() throws when a numeric param is out of range", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "prompt": "x", "width": 99999 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

        } );
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: errors > 0 (ModelCatalog.cfc does not exist).

- [ ] **Step 3: Write minimal implementation**

Create `www/cloudflareimages/ModelCatalog.cfc`:
```cfc
component {

    function init( required any transport, required string accountId, required string apiToken ) {
        variables.transport = arguments.transport;
        variables.accountId = arguments.accountId;
        variables.apiToken  = arguments.apiToken;
        variables.cache     = "";
        return this;
    }

    function listTextToImageModels() {
        if ( isArray( variables.cache ) ) {
            return variables.cache;
        }
        var url  = "https://api.cloudflare.com/client/v4/accounts/" & variables.accountId & "/ai/models/search?task=Text-to-Image";
        var resp = variables.transport.send( "GET", url, { "Authorization": "Bearer " & variables.apiToken } );
        var data = deserializeJSON( resp.body );
        if ( !( data.success ?: false ) ) {
            throw( type = "CloudflareImages.APIError", message = "Failed to list models",
                   extendedinfo = serializeJSON( data ) );
        }
        variables.cache = data.result;
        return variables.cache;
    }

    function validate( required string model, required struct options ) {
        if ( !structKeyExists( arguments.options, "prompt" ) || !len( trim( arguments.options.prompt ?: "" ) ) ) {
            throw( type = "CloudflareImages.ValidationError", message = "'prompt' is required" );
        }

        var schema = getInputSchema( arguments.model );
        if ( !isStruct( schema ) || !structKeyExists( schema, "properties" ) ) {
            return; // unknown schema -> skip the stricter checks
        }
        var props = schema.properties;
        for ( var key in arguments.options ) {
            if ( !structKeyExists( props, key ) ) {
                throw( type = "CloudflareImages.ValidationError",
                       message = "Unknown parameter '" & key & "' for model " & arguments.model );
            }
            var pd = props[ key ];
            if ( isNumeric( arguments.options[ key ] ?: "" ) ) {
                if ( structKeyExists( pd, "minimum" ) && arguments.options[ key ] < pd.minimum ) {
                    throw( type = "CloudflareImages.ValidationError", message = "'" & key & "' is below minimum " & pd.minimum );
                }
                if ( structKeyExists( pd, "maximum" ) && arguments.options[ key ] > pd.maximum ) {
                    throw( type = "CloudflareImages.ValidationError", message = "'" & key & "' is above maximum " & pd.maximum );
                }
            }
        }
    }

    private function getInputSchema( required string model ) {
        for ( var m in listTextToImageModels() ) {
            if ( ( m.name ?: "" ) EQ arguments.model ) {
                return ( structKeyExists( m, "schema" ) && structKeyExists( m.schema, "input" ) ) ? m.schema.input : {};
            }
        }
        return {};
    }

}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0`

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: ModelCatalog lists + validates against model schema"
```

---

## Task 7: CloudflareImages facade

**Files:**
- Create: `www/cloudflareimages/CloudflareImages.cfc`
- Test: `www/tests/specs/CloudflareImagesSpec.cfc`

- [ ] **Step 1: Write the failing test**

Create `www/tests/specs/CloudflareImagesSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function newClient( fake ) {
        return new cloudflareimages.CloudflareImages(
            accountId = "acct123", apiToken = "tok456",
            transport = arguments.fake, validate = false, useEnv = false
        );
    }

    function run() {
        describe( "CloudflareImages facade", function() {

            it( "throws ConfigError when creds are missing and env is disabled", function() {
                expect( function() {
                    new cloudflareimages.CloudflareImages( accountId = "", apiToken = "", useEnv = false );
                } ).toThrow( type = "CloudflareImages.ConfigError" );
            } );

            it( "generate() posts to the run URL with a Bearer header and prompt body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                var result = cf.generate( "a red fox", model = "@cf/sdxl", options = { "width": 512 } );

                var req = fake.getLastRequest();
                expect( req.method ).toBe( "POST" );
                expect( req.url ).toBe( "https://api.cloudflare.com/client/v4/accounts/acct123/ai/run/@cf/sdxl" );
                expect( req.headers[ "Authorization" ] ).toBe( "Bearer tok456" );
                var sent = deserializeJSON( req.body );
                expect( sent.prompt ).toBe( "a red fox" );
                expect( sent.width ).toBe( 512 );
                expect( isBinary( result.getBinary() ) ).toBeTrue();
            } );

            it( "imageToImage() adds image_b64 to the body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                cf.imageToImage( "make it snow", binaryDecode( PNG, "base64" ), model = "@cf/sdxl" );

                var sent = deserializeJSON( fake.getLastRequest().body );
                expect( sent ).toHaveKey( "image_b64" );
                expect( sent.prompt ).toBe( "make it snow" );
            } );

            it( "inpaint() adds image_b64 and mask to the body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                cf.inpaint( "fill it", binaryDecode( PNG, "base64" ), binaryDecode( PNG, "base64" ), model = "@cf/sdxl" );

                var sent = deserializeJSON( fake.getLastRequest().body );
                expect( sent ).toHaveKey( "image_b64" );
                expect( sent ).toHaveKey( "mask" );
            } );

            it( "listModels() delegates to the catalog", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json",
                    body: serializeJSON( { "success": true, "result": [ { "name": "@cf/m", "task": "Text-to-Image" } ] } ) } );
                var cf = newClient( fake );
                var models = cf.listModels();
                expect( models[ 1 ].name ).toBe( "@cf/m" );
            } );

        } );
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('fail',d['totalFail'],'error',d['totalError'])"
```
Expected: errors > 0 (CloudflareImages.cfc does not exist).

- [ ] **Step 3: Write minimal implementation**

Create `www/cloudflareimages/CloudflareImages.cfc`:
```cfc
component {

    function init(
        string  accountId    = "",
        string  apiToken     = "",
        string  defaultModel = "@cf/stabilityai/stable-diffusion-xl-base-1.0",
        any     transport    = "",
        boolean validate     = true,
        boolean useEnv       = true
    ) {
        variables.accountId = len( arguments.accountId ) ? arguments.accountId : ( arguments.useEnv ? resolveEnv( "CLOUDFLARE_ACCOUNT_ID" ) : "" );
        variables.apiToken  = len( arguments.apiToken )  ? arguments.apiToken  : ( arguments.useEnv ? resolveEnv( "CLOUDFLARE_API_TOKEN" ) : "" );

        if ( !len( variables.accountId ) || !len( variables.apiToken ) ) {
            throw( type = "CloudflareImages.ConfigError",
                   message = "Missing Cloudflare credentials (pass accountId/apiToken or set CLOUDFLARE_ACCOUNT_ID / CLOUDFLARE_API_TOKEN)" );
        }

        variables.defaultModel = arguments.defaultModel;
        variables.validate     = arguments.validate;
        variables.transport    = isObject( arguments.transport ) ? arguments.transport : new Transport();
        variables.normalizer   = new ResponseNormalizer();
        variables.catalog      = new ModelCatalog( variables.transport, variables.accountId, variables.apiToken );
        return this;
    }

    function generate( required string prompt, string model = "", struct options = {} ) {
        var body = duplicate( arguments.options );
        body.prompt = arguments.prompt;
        return run( resolveModel( arguments.model ), body );
    }

    function imageToImage( required string prompt, required any image, string model = "", struct options = {} ) {
        var body = duplicate( arguments.options );
        body.prompt    = arguments.prompt;
        body.image_b64 = toImageB64( arguments.image );
        return run( resolveModel( arguments.model ), body );
    }

    function inpaint( required string prompt, required any image, required any mask, string model = "", struct options = {} ) {
        var body = duplicate( arguments.options );
        body.prompt    = arguments.prompt;
        body.image_b64 = toImageB64( arguments.image );
        body.mask      = toImageB64( arguments.mask );
        return run( resolveModel( arguments.model ), body );
    }

    function listModels() {
        return variables.catalog.listTextToImageModels();
    }

    private function run( required string model, required struct body ) {
        if ( variables.validate ) {
            variables.catalog.validate( arguments.model, arguments.body );
        }
        var url = "https://api.cloudflare.com/client/v4/accounts/" & variables.accountId & "/ai/run/" & arguments.model;
        var headers = { "Authorization": "Bearer " & variables.apiToken, "Content-Type": "application/json" };
        var resp = variables.transport.send( "POST", url, headers, serializeJSON( arguments.body ) );
        return variables.normalizer.normalize( resp, arguments.model );
    }

    private function resolveModel( required string model ) {
        return len( arguments.model ) ? arguments.model : variables.defaultModel;
    }

    private function toImageB64( required any image ) {
        var bin = isBinary( arguments.image ) ? arguments.image : fileReadBinary( arguments.image );
        return binaryEncode( bin, "base64" );
    }

    private function resolveEnv( required string name ) {
        var value = "";
        try { value = getSystemSetting( arguments.name, "" ); } catch ( any e ) { value = ""; }
        if ( !len( value ) && structKeyExists( server, "system" ) && structKeyExists( server.system, "environment" )
             && structKeyExists( server.system.environment, arguments.name ) ) {
            value = server.system.environment[ arguments.name ];
        }
        return value;
    }

}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0`

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: CloudflareImages facade (generate/img2img/inpaint/listModels)"
```

---

## Task 8: Env-gated live smoke test + docs

**Files:**
- Create: `www/tests/specs/LiveSmokeSpec.cfc`, `README.md`
- Modify: `docker-compose.yml` (pass creds through), `www/index.cfm`

- [ ] **Step 1: Pass real creds into the container (optional, for live test)**

Modify `docker-compose.yml` — add an `env_file` and pass the two vars to the `lucee` service so `getSystemSetting()` can see them. The `environment:` block already exists; add the two keys:
```yaml
    env_file:
      - .env
    environment:
      LUCEE_ADMIN_PASSWORD: "admin"
      CLOUDFLARE_ACCOUNT_ID: "${CLOUDFLARE_ACCOUNT_ID:-}"
      CLOUDFLARE_API_TOKEN: "${CLOUDFLARE_API_TOKEN:-}"
```
Note: `.env` is gitignored; compose loads it automatically. Without it, the two vars are empty and the live test self-skips.

- [ ] **Step 2: Write the env-gated live smoke test**

Create `www/tests/specs/LiveSmokeSpec.cfc`:
```cfc
component extends="testbox.system.BaseSpec" {

    function hasCreds() {
        var acct = "";
        var tok  = "";
        try { acct = getSystemSetting( "CLOUDFLARE_ACCOUNT_ID", "" ); } catch ( any e ) {}
        try { tok  = getSystemSetting( "CLOUDFLARE_API_TOKEN", "" ); } catch ( any e ) {}
        return len( acct ) && len( tok );
    }

    function run() {
        describe( "live Cloudflare smoke test", function() {
            it( "generates a real image when creds are present", function() {
                if ( !hasCreds() ) {
                    expect( true ).toBeTrue(); // skipped: no creds
                    return;
                }
                var cf = new cloudflareimages.CloudflareImages( defaultModel = "@cf/black-forest-labs/flux-1-schnell" );
                var r = cf.generate( "a single red maple leaf on white", options = { "num_steps": 4 } );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( len( r.getBinary() ) ).toBeGT( 0 );
            } );
        } );
    }
}
```

- [ ] **Step 3: Restart the container so it picks up env, then run the full suite**

Run:
```bash
cd /Users/paul/workspace/cfml-image && docker compose up -d && sleep 5 && \
curl -s "http://localhost/tests/runner.cfm?reporter=json" | python3 -c "import sys,json;d=json.load(sys.stdin);print('pass',d['totalPass'],'fail',d['totalFail'],'error',d['totalError'])"
```
Expected: `fail 0 error 0` (live test passes if `.env` has real creds, otherwise self-skips and still passes).

- [ ] **Step 4: Write the README**

Create `README.md`:
```markdown
# cloudflareimages

A drop-in CFML library wrapping Cloudflare Workers AI image generation
(text-to-image, image-to-image, inpainting, model discovery).

## Install
Copy the `www/cloudflareimages/` folder into your CFML app (any folder reachable
by a mapping named `cloudflareimages`).

## Use
```cfc
cf = new cloudflareimages.CloudflareImages(); // reads CLOUDFLARE_ACCOUNT_ID / CLOUDFLARE_API_TOKEN from env
result = cf.generate( "a red fox in snow", model = "@cf/black-forest-labs/flux-1-schnell" );
result.toFile( expandPath( "./fox.png" ) );
```

Works the same across models — raw-bytes (SDXL) and base64-JSON (Flux) responses
are normalized to one `GenerationResult` (`getBinary()`, `toBase64()`, `toFile()`).

## Develop / test
```bash
docker compose up -d --build
./scripts/install-testbox.sh        # once
open http://localhost/tests/runner.cfm
```
All unit tests use a fake transport — they never call Cloudflare. The live smoke
test runs only when real creds are in `.env`.
```

- [ ] **Step 5: Update the demo page to link the tests (optional nicety)**

Modify `www/index.cfm` — add one line before `</body>`:
```cfm
  <p><a href="/tests/runner.cfm?reporter=simple">Run the test suite</a></p>
```

- [ ] **Step 6: Commit**

```bash
git add -A && git commit -m "feat: env-gated live smoke test + README"
```

---

## Self-review notes

- **Spec coverage:** facade API (Task 7), Transport seam (Task 5), normalizer raw-vs-base64 + APIError (Task 4), GenerationResult (Task 2), ModelCatalog list+validate (Task 6), config/env + ConfigError (Task 7), all four error types appear (ConfigError T7, ValidationError T6, APIError T4/T6, TransportError T5), TestBox credit-free via FakeTransport (T3 + every spec), env-gated live test (T8), `.env`/`.env.example`/gitignore (T1/T8), repo layout (T1). All spec sections map to a task.
- **Deviation from spec:** library lives at `www/cloudflareimages/` (not `src/cloudflareimages/`) so the dev container needs only its single existing bind mount — nested mounts on Docker Desktop are fragile. The folder is still the self-contained, copy-pasteable drop-in.
- **Type consistency:** `send(method,url,headers,body)` and its `{statusCode,contentType,body}` return are identical across Transport, FakeTransport, and all callers. `GenerationResult(binary,mimeType,model)` constructor and getters match every usage. `validate(model,options)` / `listTextToImageModels()` names consistent between ModelCatalog and facade.
```
