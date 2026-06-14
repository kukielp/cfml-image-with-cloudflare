component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function run() {
        describe( "ResponseNormalizer", function() {

            it( "normalizes raw PNG bytes (SDXL-style)", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) };
                var r = n.normalize( resp, "@cf/sdxl" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getMimeType() ).toBe( "image/png" );
                expect( r.getModel() ).toBe( "@cf/sdxl" );
            } );

            it( "normalizes base64 JSON (Flux-style) into identical shape", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "application/json",
                             body: serializeJSON( { "success": true, "result": { "image": PNG } } ) };
                var r = n.normalize( resp, "@cf/flux" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getBinary() ).toBe( binaryDecode( PNG, "base64" ) );
            } );

            it( "throws APIError on success:false", function() {
                var n = new cloudflareimages.ResponseNormalizer();
                var resp = { statusCode: 200, contentType: "application/json",
                             body: serializeJSON( { "success": false, "errors": [ { "code": 7000, "message": "no route" } ] } ) };
                expect( function() { n.normalize( resp, "@cf/x" ); } ).toThrow( type = "CloudflareImages.APIError" );
            } );

        } );
    }
}
