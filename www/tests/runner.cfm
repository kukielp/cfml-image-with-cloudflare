<cfscript>
    reporterName = url.reporter ?: "json";
    tb = new testbox.system.TestBox( directory = { mapping = "tests.specs", recurse = true } );
    writeOutput( tb.run( reporter = reporterName ) );
</cfscript>
