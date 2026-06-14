component extends="testbox.system.BaseSpec" {

    function modelsBody() {
        return serializeJSON( {
            "success": true,
            "result" : [
                {
                    "name"       : "@cf/test/model",
                    "task"       : "Text-to-Image",
                    "description": "test model",
                    "schema"     : { "input": { "properties": {
                        "prompt": { "type": "string" },
                        "width" : { "type": "integer", "minimum": 256, "maximum": 2048 }
                    } } }
                }
            ]
        } );
    }

    function run() {
        describe( "ModelCatalog", function() {

            it( "lists text-to-image models", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                var models = c.listTextToImageModels();
                expect( models ).toBeArray();
                expect( models[ 1 ].name ).toBe( "@cf/test/model" );
            } );

            it( "caches the model list (one transport call)", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                c.listTextToImageModels();
                c.listTextToImageModels();
                expect( fake.getCallCount() ).toBe( 1 );
            } );

            it( "validate() passes for known params", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                c.validate( "@cf/test/model", { "prompt": "a cat", "width": 512 } );
                expect( true ).toBeTrue(); // no throw
            } );

            it( "validate() throws on missing prompt", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "width": 512 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

            it( "validate() throws on unknown param", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "prompt": "x", "bogus": 1 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

            it( "validate() throws when a numeric param is out of range", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json", body: modelsBody() } );
                var c = new cloudflareimages.ModelCatalog( fake, "acct", "tok" );
                expect( function() { c.validate( "@cf/test/model", { "prompt": "x", "width": 99999 } ); } )
                    .toThrow( type = "CloudflareImages.ValidationError" );
            } );

        } );
    }
}
