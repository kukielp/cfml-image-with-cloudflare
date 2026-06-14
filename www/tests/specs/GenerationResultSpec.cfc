component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function run() {
        describe( "GenerationResult", function() {
            it( "exposes binary, mime type and model", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin, "image/png", "@cf/test" );
                expect( isBinary( r.getBinary() ) ).toBeTrue();
                expect( r.getMimeType() ).toBe( "image/png" );
                expect( r.getModel() ).toBe( "@cf/test" );
            } );

            it( "round-trips to base64", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin );
                expect( r.toBase64() ).toBe( binaryEncode( bin, "base64" ) );
            } );

            it( "writes the bytes to a file", function() {
                var bin = binaryDecode( PNG, "base64" );
                var r = new cloudflareimages.GenerationResult( bin );
                var path = getTempDirectory() & "gr_test.png";
                r.toFile( path );
                expect( fileExists( path ) ).toBeTrue();
                fileDelete( path );
            } );
        } );
    }
}
