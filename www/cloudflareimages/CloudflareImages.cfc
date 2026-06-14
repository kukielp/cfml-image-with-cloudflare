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
        return doRun( resolveModel( arguments.model ), body );
    }

    function imageToImage( required string prompt, required any image, string model = "", struct options = {} ) {
        var body = duplicate( arguments.options );
        body.prompt    = arguments.prompt;
        body.image_b64 = toImageB64( arguments.image );
        return doRun( resolveModel( arguments.model ), body );
    }

    function inpaint( required string prompt, required any image, required any mask, string model = "", struct options = {} ) {
        var body = duplicate( arguments.options );
        body.prompt    = arguments.prompt;
        body.image_b64 = toImageB64( arguments.image );
        body.mask      = toImageB64( arguments.mask );
        return doRun( resolveModel( arguments.model ), body );
    }

    function listModels() {
        return variables.catalog.listTextToImageModels();
    }

    private function doRun( required string model, required struct body ) {
        if ( variables.validate ) {
            variables.catalog.validate( arguments.model, arguments.body );
        }
        var apiUrl  = "https://api.cloudflare.com/client/v4/accounts/" & variables.accountId & "/ai/run/" & arguments.model;
        var headers = { "Authorization": "Bearer " & variables.apiToken, "Content-Type": "application/json" };
        var resp = variables.transport.send( "POST", apiUrl, headers, serializeBody( arguments.body ) );
        return variables.normalizer.normalize( resp, arguments.model );
    }

    // Cloudflare's Workers AI input params are all lowercase and the API is
    // case-sensitive. CFML's serializeJSON uppercases struct keys created via
    // dot notation, so rebuild the payload with lowercase keys (associative
    // assignment preserves case) before serializing.
    private function serializeBody( required struct body ) {
        var payload = {};
        for ( var key in arguments.body ) {
            payload[ lCase( key ) ] = arguments.body[ key ];
        }
        return serializeJSON( payload );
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
