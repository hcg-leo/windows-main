#version 330

#moj_import <minecraft:fog.glsl>
#moj_import <minecraft:dynamictransforms.glsl>
#moj_import <minecraft:projection.glsl>
#moj_import <minecraft:sample_lightmap.glsl>

in vec3 Position;
in vec4 Color;
in vec2 UV0;
in ivec2 UV2;

uniform sampler2D Sampler2;

out float sphericalVertexDistance;
out float cylindricalVertexDistance;
out vec4 vertexColor;
out vec2 texCoord0;

bool near(float a, float b) {
    return abs(a - b) < 0.002;
}

vec3 ink(vec3 c) {
    if (c.r != c.g || c.g != c.b) return c;
    if (near(c.r, 0.251)) return vec3(0.847, 0.871, 0.914);
    if (near(c.r, 0.333)) return vec3(0.482, 0.533, 0.631);
    return c;
}

void main() {
    gl_Position = ProjMat * ModelViewMat * vec4(Position, 1.0);

    sphericalVertexDistance = fog_spherical_distance(Position);
    cylindricalVertexDistance = fog_cylindrical_distance(Position);
    vertexColor = vec4(ink(Color.rgb), Color.a) * sample_lightmap(Sampler2, UV2);
    texCoord0 = UV0;
}
