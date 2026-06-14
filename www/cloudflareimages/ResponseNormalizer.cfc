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
