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
                var r = cf.generate( prompt = "a single red maple leaf on white", options = { "num_steps": 4 } );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( len( r.getBinary() ) ).toBeGT( 0 );
            } );
        } );
    }
}
