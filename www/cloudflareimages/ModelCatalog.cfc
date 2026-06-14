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
        var apiUrl = "https://api.cloudflare.com/client/v4/accounts/" & variables.accountId & "/ai/models/search?task=Text-to-Image";
        var resp = variables.transport.send( "GET", apiUrl, { "Authorization": "Bearer " & variables.apiToken } );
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
