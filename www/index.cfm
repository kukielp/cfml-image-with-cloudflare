<cfscript>
  now = dateTimeFormat( now(), "yyyy-mm-dd HH:nn:ss" );
</cfscript>
<!doctype html>
<html>
<head><title>cfml-image dev</title></head>
<body>
  <h1>Lucee 7 is alive 🔥</h1>
  <p>Lucee version: <cfoutput>#server.lucee.version#</cfoutput></p>
  <p>Rendered at: <cfoutput>#now#</cfoutput></p>
  <p>Edit <code>www/index.cfm</code> and refresh — no restart needed.</p>
  <p><a href="/tests/runner.cfm?reporter=simple">Run the test suite</a></p>
</body>
</html>
