<cfscript>
    bin = binaryDecode( "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==", "base64" );
    cfcontent( type = "image/png", variable = bin );
</cfscript>
