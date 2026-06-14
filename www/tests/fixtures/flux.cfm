<cfscript>
    cfcontent( type = "application/json" );
    writeOutput( serializeJSON( {
        "success": true,
        "result" : { "image": "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==" }
    } ) );
</cfscript>
