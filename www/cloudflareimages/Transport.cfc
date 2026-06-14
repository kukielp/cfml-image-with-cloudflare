component {

    function send( required string method, required string url, struct headers = {}, any body = "" ) {
        var httpResult = "";

        try {
            cfhttp( method = arguments.method, url = arguments.url, result = "httpResult", timeout = 120, getasbinary = "auto" ) {
                for ( var name in arguments.headers ) {
                    cfhttpparam( type = "header", name = name, value = arguments.headers[ name ] );
                }
                if ( ( isSimpleValue( arguments.body ) && len( arguments.body ) ) || isBinary( arguments.body ) ) {
                    cfhttpparam( type = "body", value = arguments.body );
                }
            }
        } catch ( any e ) {
            throw(
                type         = "CloudflareImages.TransportError",
                message      = "HTTP transport failure: " & e.message,
                extendedinfo = serializeJSON( { "url": arguments.url, "error": e.message } )
            );
        }

        var statusText = httpResult.statusCode ?: "";
        var code = val( listFirst( statusText, " " ) );

        // cfhttp sets statusCode to known failure strings when connection fails
        if ( code EQ 0 || findNoCase( "Connection Failure", statusText ) || findNoCase( "Unknown Host", statusText ) || findNoCase( "Timeout", statusText ) ) {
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
