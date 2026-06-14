component extends="testbox.system.BaseSpec" {
    function run() {
        describe( "Transport", function() {

            it( "returns binary body + content type for an image response", function() {
                var t = new cloudflareimages.Transport();
                var resp = t.send( "GET", "http://localhost:8888/tests/fixtures/raw-image.cfm", {} );
                expect( resp.statusCode ).toBe( 200 );
                expect( resp.contentType ).toInclude( "image/png" );
                expect( isBinary( resp.body ) ).toBeTrue();
            } );

            it( "returns JSON string body for a JSON response", function() {
                var t = new cloudflareimages.Transport();
                var resp = t.send( "GET", "http://localhost:8888/tests/fixtures/flux.cfm", {} );
                expect( resp.statusCode ).toBe( 200 );
                expect( resp.contentType ).toInclude( "application/json" );
                expect( isJSON( resp.body ) ).toBeTrue();
            } );

            it( "throws TransportError on connection failure", function() {
                var t = new cloudflareimages.Transport();
                expect( function() {
                    t.send( "GET", "http://localhost:9", {} );
                } ).toThrow( type = "CloudflareImages.TransportError" );
            } );

        } );
    }
}
