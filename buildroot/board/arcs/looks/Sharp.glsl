//look linear
// Sharp: Sharp-Shimmerless-Shader's sharp-shimmerless by zadpos (Woohyun-Kang), public
// domain / CC0, https://github.com/Woohyun-Kang/Sharp-Shimmerless-Shader at 2a74e7a
#if defined(VERTEX)
#if __VERSION__ >= 300
in vec4 VertexCoord; in vec4 TexCoord; out vec2 uv;
#else
attribute vec4 VertexCoord; attribute vec4 TexCoord; varying vec2 uv;
#endif
uniform mat4 MVPMatrix;
void main() { gl_Position = MVPMatrix * VertexCoord; uv = TexCoord.xy; }
#elif defined(FRAGMENT)
#if __VERSION__ >= 300
in vec2 uv; out vec4 FragColor;
#define TEX texture
#else
varying vec2 uv;
#define FragColor gl_FragColor
#define TEX texture2D
#endif
uniform vec2 OutputSize, TextureSize, InputSize;
uniform sampler2D Texture;
void main()
{
	vec2 u_scale = OutputSize / InputSize;
	vec2 v_src = uv * TextureSize;
	vec2 pixel = v_src * u_scale;
	vec2 scale = u_scale;
	vec2 invscale = 1.0 / u_scale;
	vec2 pixel_tl = floor(pixel);
	vec2 pixel_br = ceil(pixel);
	vec2 texel_tl = floor(invscale * pixel_tl);
	vec2 texel_br = floor(invscale * pixel_br);
	vec2 mod_texel = texel_br + vec2(0.5, 0.5);
	mod_texel -= (vec2(1.0, 1.0) - step(texel_br, texel_tl)) * (scale * texel_br - pixel_tl);
	FragColor = vec4(TEX(Texture, mod_texel / TextureSize).rgb, 1.0);
}
#endif
