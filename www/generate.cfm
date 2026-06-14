<cfscript>
    models = [
        "@cf/black-forest-labs/flux-1-schnell",
        "@cf/stabilityai/stable-diffusion-xl-base-1.0",
        "@cf/bytedance/stable-diffusion-xl-lightning",
        "@cf/lykon/dreamshaper-8-lcm"
    ];

    prompt      = trim( form.prompt ?: "" );
    chosenModel = form.model ?: models[ 1 ];
    didSubmit   = ( cgi.request_method == "POST" && len( prompt ) );

    imgData   = "";   // base64 PNG to render
    errorMsg  = "";   // friendly error
    needCreds = false;
    blocked   = false;
    elapsed   = 0;

    if ( didSubmit ) {
        try {
            cf = new cloudflareimages.CloudflareImages( defaultModel = chosenModel, validate = false );
            t0 = getTickCount();
            result = cf.generate( prompt = prompt, model = chosenModel, options = { "num_steps": 8 } );
            elapsed = getTickCount() - t0;
            imgData = result.toBase64();
        } catch ( "CloudflareImages.ConfigError" e ) {
            needCreds = true;
            errorMsg  = e.message;
        } catch ( any e ) {
            // Tidy Cloudflare's noisy message: drop the "Cloudflare API error:" /
            // repeated "AiError:" prefixes and the trailing request id.
            raw = e.message;
            raw = reReplaceNoCase( raw, "^Cloudflare API error:\s*", "", "one" );
            raw = reReplaceNoCase( raw, "(AiError:\s*)+", "", "all" );
            raw = trim( reReplace( raw, "\s*\([0-9a-fA-F\-]{36}\)\s*$", "", "one" ) );
            blocked  = findNoCase( "NSFW", raw ) || findNoCase( "content policy", raw ) || findNoCase( "safety", raw );
            errorMsg = raw;
        }
    }
</cfscript>
<!doctype html>
<html>
<head>
    <meta charset="utf-8">
    <title>cloudflareimages — live demo</title>
    <style>
        body { font-family: system-ui, sans-serif; max-width: 760px; margin: 2rem auto; padding: 0 1rem; color: #1a1a1a; }
        h1 { font-size: 1.4rem; }
        form { display: grid; gap: .75rem; margin: 1.5rem 0; }
        input[type=text], select { padding: .6rem; font-size: 1rem; border: 1px solid #ccc; border-radius: 6px; }
        button { padding: .7rem 1.2rem; font-size: 1rem; border: 0; border-radius: 6px; background: #f6821f; color: #fff; cursor: pointer; }
        button:hover { background: #e0760f; }
        .banner { padding: 1rem; border-radius: 8px; margin: 1rem 0; }
        .err { background: #fdecea; border: 1px solid #f5c6cb; }
        .blocked { background: #fff4e5; border: 1px solid #ffcc80; }
        .creds { background: #fff8e1; border: 1px solid #ffe082; }
        .creds code { background: #fff; padding: .1rem .3rem; border-radius: 4px; }
        .result img { max-width: 100%; border-radius: 10px; box-shadow: 0 6px 24px rgba(0,0,0,.15); }
        .meta { color: #666; font-size: .85rem; margin-top: .4rem; }
        pre { white-space: pre-wrap; word-break: break-word; }
    </style>
</head>
<body>
    <h1>cloudflareimages — live demo 🎨</h1>
    <p>Type a prompt and generate a real image via Cloudflare Workers AI.</p>

    <form method="post">
        <input type="text" name="prompt" placeholder="a red fox in snowy pine forest, cinematic"
               value="<cfoutput>#encodeForHTMLAttribute( prompt )#</cfoutput>" autofocus>
        <select name="model">
            <cfoutput>
            <cfloop array="#models#" index="m">
                <option value="#m#" <cfif m eq chosenModel>selected</cfif>>#m#</option>
            </cfloop>
            </cfoutput>
        </select>
        <button type="submit">Generate</button>
    </form>

    <cfif needCreds>
        <div class="banner creds">
            <strong>No Cloudflare credentials yet.</strong>
            <p>Add them to <code>.env</code> in the project root, then restart the container:</p>
            <pre>CLOUDFLARE_ACCOUNT_ID=your_account_id
CLOUDFLARE_API_TOKEN=your_workers_ai_token

docker compose up -d</pre>
            <p>Get a token at <em>Cloudflare dashboard → AI → Workers AI → Use REST API → Create a Workers AI API Token</em>. Your account ID is in the dashboard URL / right sidebar.</p>
        </div>
    <cfelseif blocked>
        <div class="banner blocked">
            <strong>🚫 Prompt blocked by the safety filter</strong>
            <p>Cloudflare declined this prompt: <cfoutput>#encodeForHTML( errorMsg )#</cfoutput></p>
            <p>Try rephrasing into something non-explicit and generate again.</p>
        </div>
    <cfelseif len( errorMsg )>
        <div class="banner err">
            <strong>Generation failed</strong>
            <p><cfoutput>#encodeForHTML( errorMsg )#</cfoutput></p>
        </div>
    </cfif>

    <cfif len( imgData )>
        <div class="result">
            <cfoutput>
            <img src="data:image/png;base64,#imgData#" alt="generated image">
            <div class="meta">#encodeForHTML( prompt )# &middot; #chosenModel# &middot; #numberFormat( elapsed )#ms</div>
            </cfoutput>
        </div>
    </cfif>
</body>
</html>
