"
I check on Windows that the library of the user is the one that is used, although another onnxruntime.dll is where Windows looks first: beside the program of the VM. A unit test cannot do that, because the VM of the user must stay as it is. scripts/check_library.sh makes a copy of the VM, and starts it three times:

	pharo eval ""ORTLibraryCheck writeDecoy""
	pharo eval ""ORTLibraryCheck verify""
	pharo eval ""ORTLibraryCheck verifyAfterDecoy""

The decoy is a copy of the library, where I change the version that it answers. So whoever asks the wrong library sees it.
"
Class {
	#name : 'ORTLibraryCheck',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'private' }
ORTLibraryCheck class >> check: aValue equals: anExpectedValue [

	aValue = anExpectedValue ifFalse: [
			self error: ('It is {1} instead of {2}' format: {
						 aValue.
						 anExpectedValue }) ]
]

{ #category : 'private' }
ORTLibraryCheck class >> checkDamagedLibrary [
	"It is refused, and the decoy does not take its place."

	| bytes file |
	bytes := ORTRuntime current library file binaryReadStreamDo: [ :stream | stream upToEnd ].
	file := self decoy parent / 'damaged' / self decoy basename.
	file ensureCreateFile.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: (bytes allButLast: 1000) ].
	ORTLibrary path: file.
	[
		ORTRuntime current.
		self error: 'Another library took the place of a damaged one' ]
		on: ORTLibraryError
		do: [ :error | error return ].
	ORTLibrary path: nil
]

{ #category : 'private' }
ORTLibraryCheck class >> checkFile [
	"The functions that the runtime calls are in the file of the library."

	| runtime |
	runtime := ORTRuntime current.
	self check: (self fileOf: runtime table address) asLowercase equals: runtime library file fullName asLowercase
]

{ #category : 'private' }
ORTLibraryCheck class >> checkModel [

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session |
			self
				check: ((session evaluate: {
							  ('a' -> #( #( 1 2 ) )).
							  ('b' -> #( #( 1 2 ) )) }) at: 'sum')
				equals: #( #( 2.0 4.0 ) ) ]
]

{ #category : 'private' }
ORTLibraryCheck class >> decoy [

	^ Smalltalk vm fullPath asFileReference parent / ORTLibrary fileNames first
]

{ #category : 'private' }
ORTLibraryCheck class >> decoyVersion [
	"It has as many characters as the right one."

	^ '0' , ORTDownloader version allButFirst
]

{ #category : 'private' }
ORTLibraryCheck class >> fileOf: anAddress [
	"The file of the library that holds this address."

	| module buffer size encoder |
	module := ByteArray new: 8.
	(self moduleFlags: 6 of: anAddress into: module) = 0 ifTrue: [ self error: 'No library holds this address' ].
	buffer := ByteArray new: 65536.
	size := self nameOf: (module pointerAt: 1) into: buffer size: buffer size // 2.
	encoder := ZnUTF16Encoder new
		           beLittleEndian;
		           yourself.
	^ encoder decodeBytes: (buffer first: size * 2)
]

{ #category : 'private' }
ORTLibraryCheck class >> moduleFlags: flags of: anAddress into: aByteArray [
	"The flags say that the argument is an address inside the library, and that the library may be unloaded."

	^ self ffiCall: #( int GetModuleHandleExW #( uint32 flags #, void #* anAddress #, void #* aByteArray ) ) module: 'kernel32.dll'
]

{ #category : 'private' }
ORTLibraryCheck class >> nameOf: aModule into: aByteArray size: aSize [

	^ self ffiCall: #( uint32 GetModuleFileNameW #( void #* aModule #, void #* aByteArray #, uint32 aSize ) ) module: 'kernel32.dll'
]

{ #category : 'private' }
ORTLibraryCheck class >> replaceVersionIn: bytes [
	"Answer how many times it was there."

	| version count index |
	version := ORTDownloader version asByteArray.
	count := index := 0.
	[ (index := bytes indexOfSubCollection: version startingAt: index + 1) = 0 ] whileFalse: [
			bytes at: index put: self decoyVersion first asInteger.
			count := count + 1 ].
	^ count
]

{ #category : 'checking' }
ORTLibraryCheck class >> verify [

	self check: ORTRuntime current version equals: ORTDownloader version.
	self checkFile.
	self checkModel.
	self checkDamagedLibrary.
	^ 'The library of the user is the one that is used'
]

{ #category : 'checking' }
ORTLibraryCheck class >> verifyAfterDecoy [
	"The same when the process has loaded the decoy first. The name alone gives the decoy, so the check would see it if the library was asked by its name."

	self check: self versionByName equals: self decoyVersion.
	^ self verify
]

{ #category : 'private' }
ORTLibraryCheck class >> versionByName [
	"The version of the library that Windows gives for the name alone."

	| function base |
	function := TFExternalFunction
		            fromAddress: (ExternalAddress loadSymbol: 'OrtGetApiBase' module: self decoy basename)
		            definition: (TFFunctionDefinition parameterTypes: #(  ) returnType: TFBasicType pointer).
	base := TFSameThreadRunner uniqueInstance invokeFunction: function withArguments: #(  ).
	^ ((ORTFunctionTable on: base entries: ORTApiEntry base) call: 'GetVersionString' with: #(  )) utf8StringFromCString
]

{ #category : 'checking' }
ORTLibraryCheck class >> writeDecoy [
	"Beside the program that runs now, which must be a copy."

	| bytes count |
	bytes := ORTLibrary find file binaryReadStreamDo: [ :stream | stream upToEnd ].
	count := self replaceVersionIn: bytes.
	count = 0 ifTrue: [ self error: 'The library does not hold its version' ].
	self decoy binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ].
	^ 'Written: ' , self decoy fullName
]
